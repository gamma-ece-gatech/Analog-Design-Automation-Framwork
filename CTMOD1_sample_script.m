%% Sample script for CT-MOD1 model building
% % 4/20/2026
% This script uses the soft cell model to build and simulate a
% continuous-time first-order delta sigma ADC (CT-MOD1). The soft cell
% model simulates frequency response by having each soft cell contain a tf
% object property that defines that soft cell's transfer function, and
% each soft cell corresponds with a Simulink block that can be used to
% predict the time-domain response.

% This script walks through building the CT-MOD1 with the soft cell model
% and using it to simulate the noise transfer function (NTF), the signal
% transfer function (STF), and the SNDR. Additionally, the soft cell model
% generates a spectre netlist with initial sizing estimations afterwards. 

% Preparing workspace:
clear; clc; fclose('all'); % clear workspace and close all files

% Navigate into analog automation project path
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% Add subfolders containing function definitions and Simulink library to
% the MATLAB path as well. 
addpath(genpath('analog_auto_functions'));
addpath('analog_soft_cell_library');

% Only show custom warnings, which contain the label SoftCells:general
warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
% Initialize testbench parameters
Fs = 100e6; % sampling frequency (Hz)
amplitude = 0.9; % input amplitude (V)
QTZ_b = 3; % number of bits 
M = 2^QTZ_b - 1;
N = 2^12; % number of samples
Tstop = (N - 1)/Fs; % transient simulation stop time
t = 0:1/Fs:(Tstop - 1/Fs); % transient simulation time vector

% Define the input frequency with odd/prime Mn such that Fin is not
% correlated with Fs to avoid spectral leakage.
Mn = 17; 
Fin = Fs*Mn/N; % input frequency (Hz)
OSR = 32; % oversampling ratio
near_bins = 5; % number of FFT bins around the input frequency peak that is considered part of the signal spectrum

% Initialize soft cell parameters
% The following parameters are used to perform initial sizing for the soft cells:
VCM = 0.9; 
FSR = 3.6;

% These parameters constrain the performance each soft cell can achieve by
% making them obey realistic design trade-offs:
k_factor = 1; % reduce integrator K's by this factor to avoid huge caps
Av_integ = 100; % required integrator voltage gain
fnd_integ = 3*Fs; % required integrator non-dominant pole
guess_Cin = 30e-15; % predicting the average loading capacitance between stages
comp_tp = 1/Fs/2; % maximum allowable comparator propagation time
comp_offset = 0.01; % maximum allowable comparator input-referred offset
Rsum = 100; % resistance used in current adder soft cell 
CL = 1e-12; % predicted output load


%% CREATE SOFT CELL MODEL
% Initalize Simulink model file:
mymodel = "dsm_model"; % name for Simulink model file
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    % If a file with the same name is already open, delete it and open a
    % new clean model file.
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

% Initialize soft cells using class constructors found in
% analog_auto_functions/class_constructors:

% Input sinusoidal source (output is current-type, so attenuate the voltage
% input amplitude with the resistance it sees).
sine1 = SineSource("sine1", Fin, 0, amplitude/Rsum, VCM, "current", 1, mymodel);

% Probes to look at transients in Simulink
ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
vt_sink = IVSink("vt_sink", "current", Inf, 0, 1, mymodel);
yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);

% Integrator that comprises the CT-MOD1 loop filter.
% Gain must be negative for negative feedback.
integ1 = integIVzClass("integ1", -Fs*k_factor, -Av_integ, fnd_integ, guess_Cin, 1, mymodel);

% Summer used to add the input signal and the feedback signal together
sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);

% Route the soft cells together:
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
series_route(sum1, 1, integ1, 1, mymodel);
series_route(integ1, 1, yt_sink, 1, mymodel);

% Create the QTZ using soft cells
% DAC:
rdac = RdacClass("rdac", QTZ_b, FSR, Rsum, 1, mymodel);

% DAC routing:
series_route(rdac, 1, sum1, 2, mymodel);
series_route(rdac, 1, vt_sink, 1, mymodel);

% Use a helper function to model an QTZ_b-bit flash ADC:
% ADC:
[vref, comp, vn_sink] = generate_nbit_flash(QTZ_b, VCM, Fs, comp_tp, comp_offset, CL + rdac.Cout, mymodel);

% ADC routing:
for i = 1:1:M
    series_route(integ1, 1, comp{i}, 1, mymodel);
    series_route(comp{i}, 1, rdac, i, mymodel);
end

% Complete routing with connect, checking that common-mode voltage levels
% are predicted to match at each port. 
connect_route([{sum1, integ1, rdac}, comp], sum1, 1, comp{1}, 1);

%% SIMULATE TRANSIENT RESPONSE
% Calculate max SQNR for first-order CT-MOD1:
SQNR_max = 10*log10(9*(M^2)*OSR^3/2/pi^2);

% Simulate the Simulink model:
% Set stop time and the specific output times
simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');

% extract Simulink results after the model is finished running
tout = simout.tout; % time vector
ut = simout.ut_sink.*Rsum; % input vector (*Rsum to convert back to voltage)

% Compute the reconstructed output signal from the digital outputs
% (vn_sink probes):
vn = zeros(size(ut)); 
for j = 1:1:M
    vn_sink = sprintf("vn_sink%d", j);
    vn = vn + get(simout, vn_sink);
end
vn = vn.*FSR./2./rdac.N; % scale final output vector appropriately

% Plot the Simulink transient response:
figure()
hold on;
plot(tout, ut);
plot(tout, vn);
legend("Input u(t)", "Output v[n]");
xlabel('Time (s)');
ylabel('Signal');
xlim([10/Fin 11/Fin]);
title('DSM Transient Response');
hold off;

% Compute FFT with a hodie window:
mag = abs(fft(hodie(N).*vn(1:N)));

% Calculate the SNDR
NFin = Mn; % input tone
NFB = ceil(N/(OSR*2)); % signal bandwidth
mag_eff = mag(1:NFB); % get the spectrum within the bandwidth
SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone to calculate input power
TotP = sum(mag_eff(1:NFB).^2); % compute the total spectrum power
NP = TotP - SigP; % noise power is calculated by subtracting signal power from total power

% Calculate SNDR:
SNDR = 10*log10(SigP/NP);

% Plot the FFT:
fx = linspace(0, 0.5, N/2); 
norm_out = 10*log(mag(1:N/2)) - 10*log(max(mag_eff)); % normalize to 0 dB

figure()
semilogx(fx, norm_out, 'LineWidth', 2);
hold on % must be placed after semilogx
grid on
xline(((NFin-near_bins:NFin+near_bins)/N), ':r'); % input tone
xline((NFB/N), 'k' ,'LineWidth', 2); % signal bandwidth
xlabel('Frequency [(f/fs)]');
xlim([fx(1) fx(end)])
ylabel('Spectrum [dBFs]');
title('DSM FFT');
hold off
fprintf("SNDR = %0.3f dB\tSQNR_max = %0.3f dB\n", SNDR, SQNR_max);

%% SIMULATING IMPULSE RESPONSE:
% Modify the soft cell model to simulate the impulse response of the loop
% filter:

% Remove the sinusoidal source:
% Disconnect all tf models by resetting the tf input/output names of
% adjacent connections:
ut_sink.tf.InputName = sprintf('%s_in', ut_sink.unique_name);
sum1.tf.InputName{1} = sprintf('%s_in1', sum1.unique_name);

% Disconnect and delete sine source from Simulink model:
delete_line(mymodel, sine1.unique_name + "/1", ut_sink.unique_name + "/1");
delete_line(mymodel, sine1.unique_name + "/1", sum1.unique_name + "/1");
delete_block(mymodel + "/" + sine1.unique_name);

% Delete sine source object from workspace:
delete sine1

% Create a new impulse source soft cell and route it:
sine1 = ImpulseSource("sine1", Fs, N, VCM, "current", 1, mymodel);
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
sum1.set_Ai(sum1.Ai(1)/Rsum, 1); % since input is now an impulse, current-scaling is removed

% Refresh soft cell system connections:
connect_route([{sum1, integ1, rdac}, comp], sum1, 1, comp{1}, 1);
    
% Break loop at the loop filter (integ1) output:
for i = 1:1:M
    delete_line(mymodel, integ1.unique_name + "/1", comp{i}.unique_name + "/1");
end
    
% simulate transient in Simulink to obtain impulse response:
simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
tout = simout.tout;
ut = simout.ut_sink; % loop filter input
yt = simout.yt_sink; % loop filter output

% plot the impulse response
figure()
hold on
title('Impulse Response')
stem(tout, yt);
hold off
xlabel('Time (s)');
xlim([tout(1), tout(100)])
ylabel('h[n]')

% Since NTF can be IIR, approximate it from the impulse response using arx:
data = iddata(yt, ut, 1/Fs);
sys = arx(data, [1 1 1]); % one pole, one zero, and delay = 1 for first-order system prediction

% Plot and check arx fitting success rate:
figure()
compare(data, sys);

% Compute the discrete-time NTF(z) from the impulse response:
Lz = zpk(sys); % discrete-time loop filter
NTFz = 1/(1 + Lz);

% Plot the bode response for NTF(z):
figure()
ntfz = bodeplot(NTFz); % stops around Fs/2
setoptions(ntfz, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
grid on
title("NTF(z)");

% Calculate the STF from the loop filter response and the NTF:
f = linspace(0, 2*Fs, 5000); % plot STF(f) up to 2*Fs
[b_id, a_id] = tfdata(NTFz, 'v');
[b_lr, a_lr] = tfdata(Lz, 'v');
NTFf = freqz(b_id, a_id, f, Fs); % find NTF as a function of frequency
Lf = freqz(b_lr, a_lr, f, Fs); % find the loop filter frequency response

% Compute STF as the product of the loop filter and NTF frequency responses
STFf = Lf.*NTFf;

% Compare STF, NTF, and loop filter response:
figure()
hold on
plot(f./Fs, 20*log10(abs(Lf)))
plot(f./Fs, 20*log10(abs(NTFf)))
plot(f./Fs, 20*log10(abs(STFf)), 'linewidth', 2);
hold off
legend("L(f)", "NTF(f)", "STF(f)");
title("STF(f)");
xlabel('Normalized Frequency (f/fs)')
ylabel('Magnitude (dB)');

% % close simulink model
% close_system(mymodel, 0);