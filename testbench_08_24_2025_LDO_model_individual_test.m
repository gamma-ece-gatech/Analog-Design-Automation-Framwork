%% 08.24.2025
% Simulating entire LDO model

clear; clc; 
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'LDO_model';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% input parameters
Fs = 5000; % number of samples
input_freq = 1e3;
amplitude = 10e-6;
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

vin_freq = input_freq; vin_amp = amplitude; vin_vcm = 1.8;
vref_freq = 0; vref_amp = 0; vref_vcm = 1.2;
CL = 10e-12;

% Sp:
vdo = 0.3; io_nom = 10e-3; io_max = 0.1; Rpo_max = 20; Gpo_min = 0.05; VGS_max = 0.5;
% Mv: 
Av_min = 23.75; GBW_min = 2.7e9; fnd_min = 370e6; 
% beta:
vocm = 1.5; iQ = 5e-6; GBW = 37e6;
% Co:
Co = 15e-6; ESR = 0.1;

% netlist?
netlist_only = 1;

%% create system
% create soft cell
Sp = RpvClass("Sp", vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
Mv = MvClass("Mv", Av_min, GBW_min, fnd_min, Sp.Cin(1), mymodel);
beta = PassiveAvClass("beta", vref_vcm/vocm, vref_vcm, iQ, 0, 0, 0, mymodel);
Co = integCoClass("Co", Co, ESR, mymodel);
CURRENT_LOAD = Sp.Cin(1); VICM = vref_vcm; VOCM = Mv.VDD - Sp.chart.VGS;

vin = SineSource("vin", vin_freq, vin_amp, VICM, "voltage", 0, mymodel);
vref = SineSource("vref", vref_freq, vref_amp, vref_vcm, "voltage", 0, mymodel);
vout_probe = IVSink("vout_probe", "voltage", Inf, CURRENT_LOAD, 0, mymodel);
vout_probe.set_VICM(VOCM);

% route LDO blocks
series_route(vref, 1, Mv, 1, mymodel);
series_route(vin, 1, Mv, 2, mymodel);
series_route(Mv, 1, vout_probe, 1, mymodel);

% complete tf routing
H = connect_route({Mv},Mv, 1, Mv, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);

%% bode plot of frequency response
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h, 'FreqUnits', 'Hz');

%% netlist automation
netlist_top = netlist_top_level_gen(Mv.VDD, Mv.VSS, dump, Mv.PDK);
netlist_Mv = netlist_soft_cell_gen(Mv, netlist_top, dump);
netlist_vout_probe = netlist_soft_cell_gen(vout_probe, netlist_top, dump);
netlist_vin = netlist_soft_cell_gen(vin, netlist_top, dump);
netlist_vref = netlist_soft_cell_gen(vref, netlist_top, dump);

[ocn0, net0, data0_mag, data0_phase] =  ocn_plot_gain_mag_phase_d2s(Mv.src_blocks{1}.net, Mv.src_blocks{2}.net, Mv.dst_blocks{1}.net, netlist_top, dump);
[ocn1, net1, data1] = ocn_extract_caps(Mv, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_oppoint("gm", Mv, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm_buffer", Mv, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase_d2s(Mv.src_blocks{1}.net, Mv.src_blocks{2}.net, "Mv_vs", netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("Mv_vs", Mv.dst_blocks{1}.net, 0, netlist_top, dump);

% produce shellscript
netlist_cell = {net0; net1; net2; net3; net4; net5};
ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
if netlist_only
    close_system(mymodel, 0); return; 
end

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data0_mag), fullfile(dump, data0_phase), 0);

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);

%% post-simulation extraction
[Cin, Cout, Cs] = post_extract_caps(fullfile(dump, data1));
gm_Av = post_extract_oppoint(fullfile(dump, data2));
gain_Av = post_extract_DC_gain(fullfile(dump, data4_mag));
Rs = gain_Av/gm_Av;
gm_buffer = post_extract_oppoint(fullfile(dump, data3));
gain_buffer = post_extract_DC_gain(fullfile(dump, data5_mag));
Rout = gain_buffer/gm_buffer;

%% back-annotation
Mv.backannotate_gm_OTA(gm_Av);
Mv.backannotate_Rs(Rs);
Mv.backannotate_Rout(Rout);
Mv.backannotate_gm_buffer(gm_buffer);
Mv.backannotate_inherent_Cin(Cin, 2);
Mv.backannotate_inherent_Cout(Cout);
Mv.backannotate_Cs(0.5e-14);
Hnew = connect_route({Mv}, Mv, 1, Mv, 1);

% re-evaluate bode function
[Hnewb, Hnewa] = ss2tf(Hnew.A, Hnew.B, Hnew.C, Hnew.D);
Hnew_tf = tf(Hnewb, Hnewa);

% get phase margin
[~, PMnew, ~, omega_pmnew] = margin(Hnew_tf);
fprintf('DC is %0.1f V/V. Bandwidth is %sHz.\n', dcgain(Hnew_tf), num2spectre(bandwidth(Hnew_tf)/2/pi));
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PMnew, num2spectre(omega_pmnew/2/pi));

[sim_mag, sim_phase, ~] = bode(Hnew, w);
sim_mag = 20.*log10(sim_mag);

[sim_mag_old, sim_phase_old, ~] = bode(H, w);
sim_mag_old = 20.*log10(sim_mag_old);

% plot figure
figure()
title("Netlist vs. Model")
hold on
yyaxis left
plot(slog, squeeze(sim_mag));
plot(slog, gain_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(sim_phase));
plot(slog, gain_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

% % plot figure
% figure()
% title("Before vs. After Back-annotation")
% hold on
% yyaxis left
% plot(slog, squeeze(sim_mag_old));
% plot(slog, squeeze(sim_mag));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog, squeeze(sim_phase_old));
% plot(slog, squeeze(sim_phase));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Old Gain', 'New Gain', 'Old Phase', 'New Phase');
% hold off

%% close simulink model
close_system(mymodel, 0);
