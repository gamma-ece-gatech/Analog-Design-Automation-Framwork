%% 4/05/2026
% modeling CT-MOD2 with new soft cell arrangement

% clear; clc; fclose('all');
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');
% add delta-sigma model path
addpath('..\Aman_delta_sigma_models');

% only show custom warnings
warning('off', 'all');
warning('on', 'SoftCells:general');

%% initialize testbench
% mymodel = '..\Aman_delta_sigma_models\Second_Order_modified';
mymodel = "dsm_model";
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
% open_system(mymodel); % open existing ideal CT-MOD2 model
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

%% parameters
% testbench parameters
Fs = 100e6;
amplitude = 0.9;
QTZ_b = 3;

N = 2^12; % number of samples
M = 713;
Tstop = N/Fs;
Fin = Fs*M/N;
OSR = 32; % for the output LPF
near_bins = 8;
t = 0:1/Fs:Tstop;
k1 = 1.5; k2 = 1; % from textbook

% soft cell model parameters
VCM = 0.9; 
FSR = 1.8;

% integrators
k_factor = 1; % reduce integrator K's by this factor to avoid huge caps
Av_integ = 100;
fnd_integ = 3*Fs;
GBW_min = Fs;
Cs = 500e-15;
guess_Cin = 30e-15;
C2 = 1/k2/Fs/Av_integ/k_factor;

% comparator
comp_tp = 1/Fs/2;
comp_offset = 0.01;
output_CL = 1e-12;

% sum1
Rsum = 100;

% sum2
sumBW = 2*pi*Fs; % = 1/(RC)
R1 = 1/sumBW/C2;
C1 = k1*C2; % k1 = C1/C2

%% create system
% create soft cells
sine1 = SineSource("sine1", Fin, 0, amplitude, 0.9, "current", 1, mymodel);

ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);
vt_sink = IVSink("vt_sink", "current", Inf, 0, 1, mymodel);
integ1 = integIVoClass("integ1", -Fs*k_factor, -Av_integ, GBW_min, Cs, guess_Cin, 1, mymodel);
integ2 = integIVzClass("integ2", k2*Fs*k_factor, Av_integ, fnd_integ, guess_Cin, 1, mymodel);
sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);
sum2 = RCnetSumFBClass("sum2", {"+", "+"}, [R1, Inf], [0, C1], Inf, 0, 1, mymodel);

% soft cell routing
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
series_route(sum1, 1, integ1, 1, mymodel);
series_route(integ1, 1, sum2, 1, mymodel);
series_route(integ1, 1, sum2, 2, mymodel);
series_route(sum2, 1, integ2, 1, mymodel);
series_route(integ2, 1, yt_sink, 1, mymodel);

% create QTZ
rdac = RdacClass("rdac", QTZ_b, FSR, Rsum, 1, mymodel);
series_route(rdac, 1, sum1, 2, mymodel);
series_route(rdac, 1, vt_sink, 1, mymodel);
soft_cell_array = {sum1, sum2, integ1, integ2, rdac};

switch QTZ_b
    case 1
        vref1 = VCM;
    case 2
        vref1 = 0.5*VCM; vref2 = 1.5*VCM;
    case 3
        vref1 = 0.25*VCM; vref2 = 0.75*VCM; vref3 = 1.25*VCM; vref4 = 1.75*VCM;
end

% 1b: 
vr1 = ConstSource("vr1", vref1, "voltage", 1, mymodel);
comp1 = ClkCompClass("comp1", comp_tp, comp_offset, output_CL, 1, mymodel);
comp1.set_Fs(Fs)
vn1_sink = IVSink("vn1_sink", "voltage", Inf, output_CL, 1, mymodel);
series_route(integ2, 1, comp1, 1, mymodel);
series_route(vr1, 1, comp1, 2, mymodel);
series_route(comp1, 1, vn1_sink, 1, mymodel);
series_route(comp1, 1, rdac, 1, mymodel);
soft_cell_array{end+1} = comp1;

if QTZ_b > 1
    % 2b:
    vr2 = ConstSource("vr2", vref2, "voltage", 1, mymodel);
    comp2 = ClkCompClass("comp2", comp_tp, comp_offset, output_CL, 1, mymodel);
    comp2.set_Fs(Fs)
    vn2_sink = IVSink("vn2_sink", "voltage", Inf, output_CL, 1, mymodel);
    series_route(integ2, 1, comp2, 1, mymodel);
    series_route(vr2, 1, comp2, 2, mymodel);
    series_route(comp2, 1, vn2_sink, 1, mymodel);
    series_route(comp2, 1, rdac, 2, mymodel);
    soft_cell_array{end+1} = comp2;
end

if QTZ_b > 2
    % 3b:
    vr3 = ConstSource("vr3", vref3, "voltage", 1, mymodel);
    comp3 = ClkCompClass("comp3", comp_tp, comp_offset, output_CL, 1, mymodel);
    comp3.set_Fs(Fs)
    vn3_sink = IVSink("vn3_sink", "voltage", Inf, output_CL, 1, mymodel);
    series_route(integ2, 1, comp3, 1, mymodel);
    series_route(vr3, 1, comp3, 2, mymodel);
    series_route(comp3, 1, vn3_sink, 1, mymodel);
    series_route(comp3, 1, rdac, 3, mymodel);
    soft_cell_array{end+1} = comp3;

    vr4 = ConstSource("vr4", vref4, "voltage", 1, mymodel);
    comp4 = ClkCompClass("comp4", comp_tp, comp_offset, output_CL, 1, mymodel);
    comp4.set_Fs(Fs)
    vn4_sink = IVSink("vn4_sink", "voltage", Inf, output_CL, 1, mymodel);
    series_route(integ2, 1, comp4, 1, mymodel);
    series_route(vr4, 1, comp4, 2, mymodel);
    series_route(comp4, 1, vn4_sink, 1, mymodel);
    series_route(comp4, 1, rdac, 4, mymodel);
    soft_cell_array{end+1} = comp4;
end


%% simulate response
SQNR_max = 10*log10(15*(2^(QTZ_b - 1))^2*OSR^5/2/pi^4);
f = linspace(0, 2*Fs, 5000);

% SIMULATE AC RESPONSE
% complete tf routing
connect_route(soft_cell_array, sum1, 1, comp1, 1);

% GET NTF/STF
% calculate NTF
% original_integ_tf = integ2.tf;
% integ1.tf.Denominator{1} = [1 0];
% sum2.tf.Numerator{1} = 1;
% sum2.tf.Numerator{2} = [k1/Fs 0];
% integ2.tf.Denominator{1} = [1 0];
Ls = integ1.tf*integ2.tf*(tf(sum2.tf.Numerator{1}, sum2.tf.Denominator{1}) + tf(sum2.tf.Numerator{2}, sum2.tf.Denominator{2}));
L1z = c2d(Ls, 1/Fs, 'zoh');
NTFz = 1/(1 + L1z);

figure()
ntfz = bodeplot(NTFz); % stops around Fs/2
setoptions(ntfz, 'FreqUnits', 'Hz');
grid on
% xticks(10.^([2 3 4 5 6 7 8 9]))
% yticks(-130:20:10)
title("NTF(z)");

% calculate STF
NTFf = freqz(NTFz.Numerator{1}, NTFz.Denominator{1}, f, Fs);
Lf = freqs(Ls.Numerator{1}, Ls.Denominator{1}, 2.*pi.*f);
STFf = Lf.*NTFf;

figure()
hold on
plot(f./Fs, 20*log10(abs(STFf)), 'linewidth', 2);
plot(f./Fs, 20*log10(abs(NTFf)))
plot(f./Fs, 20*log10(abs(Lf)))
hold off
legend("STF(f)", "NTF(f)", "L(f)")
title("STF(f)");
xlabel('Normalized Frequency (f/fs)')
ylabel('Magnitude (dB)')

% SIMULATE TRANSIENT
% set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
tout = simout.tout;
ut = simout.ut_sink;
vn1 = simout.vn1_sink;
switch QTZ_b
    case 1
        vn = vn1*FSR/2/rdac.N;
    case 2
        vn2 = simout.vn2_sink;
        vn = (vn1 + vn2)*FSR/2/rdac.N;
    case 3
        vn2 = simout.vn2_sink;
        vn3 = simout.vn3_sink;
        vn4 = simout.vn4_sink;
        vn = (vn1 + vn2 + vn3 + vn4)*FSR/2/rdac.N;
end
vt = simout.vt_sink;

figure()
hold on;
plot(tout, ut);
plot(tout, vn);
plot(tout, vt);
legend("Input u(t)", "Output v[n]", "DAC Out v(t)");
xlabel('Time (s)');
ylabel('Signal');
xlim([10/Fin 11/Fin]);
title('DSM Transient Response');
hold off;

% extract FFT
mag = abs(fft(hodie(N).*vn(1:N)));
% mag_in = abs(fft(hodie(N).*ut(1:N)));

% power calculations
NFin = M; % input tone
NFB = ceil(N/(OSR*2)); % signal bandwidth
mag_eff = mag(1:NFB);
SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone too
TotP = sum(mag_eff(1:NFB).^2);
NP = TotP - SigP;

SNDR = 10*log10(SigP/NP);
% ENOB = (SNDR-1.76)/6.02;
% Pnoise = 10*log10(NP);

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