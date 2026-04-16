%% 4/05/2026
% modeling CT-MOD1 with new soft cell arrangement

clear; clc; fclose('all');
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
QTZ_b = 1;

N = 2^12; % number of samples
Mn = 17;
Tstop = N/Fs;
Fin = Fs*Mn/N;
OSR = 32; % for the output LPF
near_bins = 8;
t = 0:1/Fs:Tstop;

% soft cell model parameters
VCM = 0.9; 
FSR = 1.8;
M = 2^(QTZ_b - 1);

% integrators
% NOTE: for CS miller integrator, because Rin is small, Cc must be huge to
% establish low BW --> prefer 2-stage op-amp
k_factor = 1; % reduce integrator K's by this factor to avoid huge caps
Av_integ = 100;
fnd_integ = 3*Fs;
guess_Cin = 30e-15;

% comparator
comp_tp = 1/Fs/2;
comp_offset = 0.01;
output_CL = 1e-12;

% sum1
Rsum = 100;

%% create system
% create soft cells
sine1 = SineSource("sine1", Fin, 0, amplitude/Rsum, VCM, "current", 1, mymodel);
ut_sink = IVSink("ut_sink", "current", Inf, 0, 1, mymodel);
yt_sink = IVSink("yt_sink", "voltage", Inf, 0, 1, mymodel);
vt_sink = IVSink("vt_sink", "current", Inf, 0, 1, mymodel);
sum_sink = IVSink("sum_sink", "current", Inf, 0, 1, mymodel);
integ1 = integIVzClass("integ1", -Fs*k_factor, -Av_integ, fnd_integ, guess_Cin, 1, mymodel);
sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);

% soft cell routing
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
series_route(sum1, 1, integ1, 1, mymodel);
series_route(sum1, 1, sum_sink, 1, mymodel);
series_route(integ1, 1, yt_sink, 1, mymodel);

% create QTZ
rdac = RdacClass("rdac", QTZ_b, FSR, Rsum, 1, mymodel);
series_route(rdac, 1, sum1, 2, mymodel);
series_route(rdac, 1, vt_sink, 1, mymodel);
[vref, comp, vn_sink] = generate_nbit_flash(QTZ_b, VCM, Fs, comp_tp, comp_offset, output_CL + rdac.Cout, mymodel);
for i = 1:1:M
    series_route(integ1, 1, comp{i}, 1, mymodel);
    series_route(comp{i}, 1, rdac, i, mymodel);
end

% complete tf routing
connect_route([{sum1, integ1, rdac}, comp], sum1, 1, comp{1}, 1);

%% simulate response
SQNR_max = 10*log10(9*(2^(QTZ_b - 1))^2*OSR^3/2/pi^2);
f = linspace(0, 2*Fs, 5000);

% SIMULATE AC RESPONSE
% calculate NTF
Ls = sum1.tf.Numerator{1}*integ1.tf;
L1z = c2d(Ls, 1/Fs, 'zoh');
NTFz = 1/(1 + L1z);

figure()
ntfz = bodeplot(NTFz); % stops around Fs/2
setoptions(ntfz, 'FreqUnits', 'Hz');
grid on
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
ut = simout.ut_sink.*Rsum;
vn = zeros(size(ut));
for j = 1:1:M
    vn_sink = sprintf("vn_sink%d", j);
    vn = vn + get(simout, vn_sink);
end
vn = vn.*FSR./2./rdac.N;
vt = simout.vt_sink.*Rsum;
yt = simout.yt_sink;
sumt = simout.sum_sink;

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

% FURTHER DEBUGGING
figure()
title('DSM Transient Response');
subplot(2, 1, 1)
plot(tout, yt);
legend("Integrator Output y(t)");
xlabel('Time (s)');
ylabel('Signal');
xlim([10/Fin 11/Fin]);
subplot(2, 1, 2)
hold on;
plot(tout, ut);
plot(tout, vt);
plot(tout, sumt);
legend("Input u(t)", "DAC Out v(t)", "Error Signal e(t)");
xlabel('Time (s)');
ylabel('Signal');
xlim([10/Fin 11/Fin]);
hold off;

% extract FFT
mag = abs(fft(hodie(N).*vn(1:N)));
% mag_in = abs(fft(hodie(N).*ut(1:N)));

% power calculations
NFin = Mn; % input tone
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

% figure()
% hold on;
% plot(tout, vn_mod1);
% plot(tout, vn_mod2);
% legend("CT-MOD1", "CT-MOD2");
% xlabel('Time (s)');
% ylabel('Signal');
% xlim([10/Fin 11/Fin]);
% title('v[n]');
% hold off;
% 
% figure()
% ntfz = bodeplot(NTFz_mod1, NTFz_mod2); % stops around Fs/2
% setoptions(ntfz, 'FreqUnits', 'Hz');
% grid on
% title("NTF(z)");
% legend("CT-MOD1", "CT-MOD2");