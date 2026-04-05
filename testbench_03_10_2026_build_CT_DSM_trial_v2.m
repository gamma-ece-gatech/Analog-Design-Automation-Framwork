%% 3/10/2026
% modeling CT-MODs trial

clear; clc; fclose('all');
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');
% add delta-sigma model path
addpath('..\Aman_delta_sigma_models\');

%% initialize testbench
% mymodel = '..\Aman_delta_sigma_models\CTMOD1';
% mymodel = '..\Aman_delta_sigma_models\First_Order_modified';
mymodel = "dsm_model";
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
% open_system(mymodel); % open existing ideal CT-MOD1 model
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

%% parameters
% testbench parameters
Fs = 100e6;
amplitude = 0.8;
FSR = 2;

N = 2^12; % number of samples
M = 37;
Tstop = N/Fs;
Fin = Fs*M/N;
OSR = 8; % for the output LPF
B = 1;
near_bins = 5;
t = 0:1/Fs:Tstop;

% soft cell model parameters
K_integ = Fs;
Av_integ = 100;
fnd_integ = 3*Fs;
comp_Cin = 30e-15; % guessing
comp_offset = 0.1;
comp_tp = 1/Fs/2;
output_CL = 1e-12;

%% create system
% create soft cells
sine1 = SineSource("sine1", Fin, 0, amplitude, 0.9, "current", 0, mymodel);
vdc = SineSource("vdc", Fin, 0, 0, 0.9, "voltage", 0, mymodel);
ut_sink = IVSink("ut_sink", "current", Inf, 0, 0, mymodel);
yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 0, mymodel);
integ1 = integIVClass("integ1", -K_integ, -Av_integ, fnd_integ, comp_Cin, 0, mymodel);
adc = ClkCompClass("adc", comp_tp, comp_offset, output_CL, mymodel);
vn_sink = IVSink("vn_sink", "voltage", Inf, output_CL, 0, mymodel);

% soft cell routing
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(vdc, 1, adc, 2, mymodel);
series_route(integ1, 1, adc, 1, mymodel);
series_route(integ1, 1, yt_sink, 1, mymodel);
series_route(adc, 1, vn_sink, 1, mymodel);

% add clock
adc.set_Fs(Fs)

% close FB 
adc.output_type = "current"; % modeling the resistor dac
sum1 = feedback_route_current("sum1", "+", 100, sine1, 1, adc, 1, integ1, 1, integ1, 1, {integ1, adc}, mymodel);
sum1.VOCM = integ1.VICM;

% complete tf routing
[H, L] = connect_route_with_openloop({integ1, adc, sum1}, sum1, 1, adc, 1, integ1.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% calculate NTF manually (NTF = vn/e = vn/(yt - vn) = 1/(yt/vn - 1)
N_tf = 1/(integ1.tf*adc.tf(1) - 1);

%% bode plot of frequency response
figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h, 'FreqUnits', 'Hz');

figure()
l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
setoptions(l, 'FreqUnits', 'Hz');

figure()
n = bodeplot(N_tf, {(10*2*pi), ((10e9)*2*pi)});
setoptions(n, 'FreqUnits', 'Hz');

% get phase margin
[~, PM, ~, omega_pm] = margin(L_tf);
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

%% simulate model
set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
tout = simout.tout;
ut = simout.ut_sink - 0.9;
vn = simout.vn_sink;
yt = simout.yt_sink - 0.9;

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

figure()
hold on;
subplot(3, 1, 1);
plot(tout, ut);
xlim([10/Fin 11/Fin]);
ylabel('ut');
subplot(3, 1, 2);
plot(tout, yt - vn);
xlim([10/Fin 11/Fin]);
ylabel('yt - vn');
subplot(3, 1, 3);
plot(tout, vn);
xlim([10/Fin 11/Fin]);
ylabel('vn');
xlabel('Time (s)');
hold off;

% extract FFT
vn_data = vn; %vn.data;
mag = abs(fft(hodie(N).*vn_data(1:N)));
% mag_in = abs(fft(hodie(N).*ut(1:N)));
% mag = mag(1:N);

% power calculations
NFin = M; % input tone
NFB = ceil(N/(OSR*2)); % signal bandwidth
mag_eff = mag(1:NFB);
SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone too
TotP = sum(mag_eff(1:NFB).^2);
NP = TotP - SigP;

SNDR = 10*log10(SigP/NP);
SQNR_max = 10*log10(9*B^2*OSR^3/2/pi^2);
ENOB = (SNDR-1.76)/6.02;
Pnoise = 10*log10(NP);

% plot FFT
fx = linspace(0, 0.5, N/2);
norm_out = 10*log(mag(1:N/2)) - 10*log(max(mag_eff));
% norm_in = 10*log(mag_in(1:N/2)) - 10*log(max(mag_eff));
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

% %% close simulink model
% close_system(mymodel, 0);