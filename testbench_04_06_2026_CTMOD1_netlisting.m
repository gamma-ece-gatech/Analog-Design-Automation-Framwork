%% 4/06/2026
% netlisting CT-MOD1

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
mymodel = "dsm_model";
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

%% parameters
% testbench parameters
Fs = 100e6;
amplitude = 1.8;
QTZ_b = 1;
netlist_only = 1;

N = 2^10; % number of samples
Mn = 7;
Tstop = (N - 1)/Fs;
Fin = Fs*Mn/N;
OSR = 32; % for the output LPF
near_bins = 5;
t = 0:1/Fs:(Tstop - 1/Fs);

% soft cell model parameters
VCM = 0.9; 
FSR = 1.8*2;
M = 2^QTZ_b - 1;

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
integ1 = integIVzClass("integ1", -Fs*k_factor, -Av_integ, fnd_integ, guess_Cin, 1, mymodel);
sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);

% soft cell routing
series_route(sine1, 1, ut_sink, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
series_route(sum1, 1, integ1, 1, mymodel);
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

%% evaluate frequency response
% SIMULATE AC RESPONSE

% GET NTF/STF
f = linspace(0, 2*Fs, 5000);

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

%% netlist automation
% if we're creating new netlists, delete old folder contents
if netlist_only 
    delete(fullfile(dump, "*.txt"));
    delete(fullfile(dump, "*.scs"));
    delete(fullfile(dump, "*.ocn"));
end

% generate netlists
netlist_top = netlist_top_level_gen(rdac.VDD, rdac.VSS, dump, rdac.PDK);
netlist_sine1 = netlist_soft_cell_gen(sine1, netlist_top, dump);
netlist_vr1 = netlist_soft_cell_gen(vref{1}, netlist_top, dump); 
netlist_sum1 = netlist_soft_cell_gen(sum1, netlist_top, dump);
netlist_comp1 = netlist_soft_cell_gen(comp{1}, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_rdac = netlist_soft_cell_gen(rdac, netlist_top, dump);
netlist_vn = netlist_soft_cell_gen(vn_sink{1}, netlist_top, dump);
subckts = {netlist_sum1; netlist_comp1; netlist_integ1; netlist_rdac};

% generate simulations
[ocn0, net0, data0] = ocn_plot_net_tran_response(1/Fs, Tstop, sine1.tf.OutputName{1}, 1, netlist_top, dump);
[ocn1, net1, data1] = ocn_plot_net_tran_response(1/Fs, Tstop, integ1.tf.OutputName{1}, 1, netlist_top, dump);
[ocn2, net2, data2] = ocn_plot_net_tran_response(1/Fs, Tstop, comp{1}.tf.OutputName{1}, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_plot_net_tran_response(1/Fs, Tstop, rdac.tf.OutputName{1}, 1, netlist_top, dump);

% produce shellscript
netlist_cell = {net0; net1; net2; net3};
ocn_cell = {ocn0; ocn1; ocn2; ocn3};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
if netlist_only
    files_cell = [subckts; unique(string(netlist_cell)); unique(string(ocn_cell)); {myshellscript}];
    ssh_upload(files_cell, "gamma2", "~/analog_automation/netlist");
    close_system(mymodel, 0); 
    return; 
end

try
    % download files from server (requires password-less SSH)
    system("scp gamma2:~/analog_automation/netlist/*.txt " + dump);
catch
    fprintf("Downloading files from SSH failed!\n")
end

%% simulate transient response and FFT
SQNR_max = 10*log10(9*M^2*OSR^3/2/pi^2);

% extract simulation results
plot_flag = 0;
[ut_tran, tnet] = post_plot_tran_response(fullfile(dump, data0), plot_flag);
[yt_tran, ~] = post_plot_tran_response(fullfile(dump, data0), plot_flag);
[vn_tran, ~] = post_plot_tran_response(fullfile(dump, data0), plot_flag);
[vt_tran, ~] = post_plot_tran_response(fullfile(dump, data0), plot_flag);

csv = readtable(fullfile(dump, 'ctmod1_voutd_short.csv'));

% % plot transient reponses
% figure()
% hold on
% plot(tnet, ut_tran);
% plot(tnet, yt_tran);
% plot(tnet, vn_tran);
% plot(tnet, vt_tran);
% legend("u(t)", "y(t)", "v[n]", "v(t)");
% title("Netlist Transient Response");
% xlabel("Time (s)");
% ylabel("Voltage(V)");
% hold off

% extract FFT
% mag = abs(fft(hodie(N).*vn_tran(1:N)));
figure()
plot(csv.voutdX, csv.voutdY);
title("Netlist Transient Response");
xlabel("Time (s)");
ylabel("Voltage(V)");
mag = abs(fft(hodie(length(csv.voutdY)).*csv.voutdY));

% power calculations
NFin = Mn; % input tone
NFB = ceil(N/(OSR*2)); % signal bandwidth
mag_eff = mag(1:NFB);
SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone too
TotP = sum(mag_eff(1:NFB).^2);
NP = TotP - SigP;

SNDR1 = 10*log10(SigP/NP);
% ENOB = (SNDR-1.76)/6.02;
% Pnoise = 10*log10(NP);

% plot FFT
fx = linspace(0, 0.5, N/2);
norm_out1 = 10*log(mag(1:N/2)) - 10*log(max(mag_eff));
figure()
semilogx(fx, norm_out1, 'LineWidth', 2);
hold on % must be placed after semilogx
grid on
xline(((NFin-near_bins:NFin+near_bins)/N), ':r'); % input tone
xline((NFB/N), 'k' ,'LineWidth', 2); % signal bandwidth
xlabel('Frequency [(f/fs)]');
xlim([fx(1) fx(end)])
ylabel('Spectrum [dBFs]');
title('DSM FFT (Netlisting)');
hold off

fprintf("Netlist: SNDR = %0.3f dB\tSQNR_max = %0.3f dB\n", SNDR1, SQNR_max);

% SIMULATE TRANSIENT
% set_param(mymodel, ZeroCrossAlgorithm = "Adaptive");
simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
tout = simout.tout;
ut = simout.ut_sink.*Rsum;
vn1 = simout.vn_sink1;
vn = vn1*FSR/2/rdac.N;
vt = simout.vt_sink;

% figure()
% hold on;
% plot(tout, ut);
% plot(tout, vn);
% plot(tout, vt);
% legend("Input u(t)", "Output v[n]", "DAC Out v(t)");
% xlabel('Time (s)');
% ylabel('Signal');
% xlim([1/Fin 2/Fin]);
% title('DSM Transient Response');
% hold off;

% extract FFT
mag = abs(fft(hodie(N).*vn(1:N)));
% mag_in = abs(fft(hodie(N).*ut(1:N)));

% power calculations
mag_eff = mag(1:NFB);
SigP = sum(mag_eff(NFin-near_bins:NFin+near_bins).^2); % get near_bins bins around input tone too
TotP = sum(mag_eff(1:NFB).^2);
NP = TotP - SigP;

SNDR2 = 10*log10(SigP/NP);
% ENOB = (SNDR-1.76)/6.02;
% Pnoise = 10*log10(NP);

% plot FFT
norm_out2 = 10*log(mag(1:N/2)) - 10*log(max(mag_eff));
figure()
semilogx(fx, norm_out2, 'LineWidth', 2);
hold on % must be placed after semilogx
grid on
xline(((NFin-near_bins:NFin+near_bins)/N), ':r'); % input tone
xline((NFB/N), 'k' ,'LineWidth', 2); % signal bandwidth
xlabel('Frequency [(f/fs)]');
xlim([fx(1) fx(end)])
ylabel('Spectrum [dBFs]');
title('DSM FFT');
hold off

fprintf("Model: SNDR = %0.3f dB\tSQNR_max = %0.3f dB\n", SNDR2, SQNR_max);

%% close simulink model
close_system(mymodel, 0);

figure()
title("DSM Transient Response");
hold on;
plot(tout, ut);
plot(tout, vn);
plot(csv.voutdX, csv.voutdY);
legend("Model u(t)", "Model v[n]", "Net v[n]");
xlabel('Time (s)');
ylabel('Signal');
xlim([0/Fin 2/Fin]);
hold off;

figure()
semilogx(fx, norm_out1, fx, norm_out2);
hold on
grid on
xline((NFB/N), 'k' ,'LineWidth', 2); % signal bandwidth
legend("Netlist", "Model", "Bandwidth");
xlim([fx(1) fx(end)]);
xlabel('Frequency [(f/fs)]');
ylabel('Spectrum [dBFs]');
title('DSM FFT');
hold off