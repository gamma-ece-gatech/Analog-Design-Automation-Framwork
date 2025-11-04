beta%% 08.24.2025
% Simulating entire LDO model

clear; clc; close all
cd 'C:\Users\sandr\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'LDO_model';
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% input parameters
Fs = 20000; % number of samples
input_freq = 1e4;
amplitude = 0.5;
t_start = 0;
t_stop = 1000/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

vin_freq = input_freq; vin_amp = amplitude; vin_vcm = 1.8;
vref_freq = 0; vref_amp = 0; vref_vcm = 1.2;
CL = 10e-12;

% Sp:
vdo = 0.3; io_nom = 10e-3; io_max = 0.1; Rpo_max = 20; Gpo_min = 0.05; VGS_max = 0.5;
% Mv: 
Av_min = 23.75; GBW_min = 2.7e9; fnd_min = 100e6; 
% beta:
vocm = 1.5; iQ = 5e-6; GBW = 37e6;
% Co:
Co = 5e-6; ESR = 0.1;

%% netlist?
netlist_only = 0;

%% create system
% create soft cells
% vin = SineSource("vin", vin_freq, vin_amp, vin_vcm, "voltage", 0, mymodel);
vin = PulseSource("vin", vin_freq, 0, 0.5, 1e-12, vin_vcm, "voltage", 0, mymodel);
vref = SineSource("vref", vref_freq, vref_amp, vref_vcm, "voltage", 0, mymodel);
vout_probe = IVSink("vout_probe", "voltage", vocm/io_nom, CL, 0, mymodel);
vin_probe = IVSink("vin_probe", "voltage", 0, 0, 0, mymodel);

Sp = GpClass("Sp", vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
Mv = MvClass("Mv", Av_min, GBW_min, fnd_min, Sp.Cin(1), mymodel);
beta = PassiveAvClass("beta", vref_vcm/vocm, vref_vcm, iQ, 0, CL, 0, mymodel);
Co = integCoClass("Co", Co, ESR, "current", mymodel);

% route LDO blocks
series_route(vref, 1, Mv, 2, mymodel);
series_route(Mv, 1, Sp, 1, mymodel);
series_route(vin, 1, Sp, 2, mymodel);
series_route(Sp, 1, Co, 1, mymodel);
series_route(Co, 1, beta, 1, mymodel);
series_route(beta, 1, Mv, 1, mymodel);

% finish routing simulink testbench
series_route(vin, 1, vin_probe, 1, mymodel);
series_route(Co, 1, vout_probe, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({beta, Co, Mv, Sp}, Sp, 2, Co, 1, Mv.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% get phase margin
[~, PM, ~, omega_pm] = margin(L_tf);
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

%% netlist automation
% generate netlists
netlist_top = netlist_top_level_gen(Mv.VDD, Mv.VSS, dump, Mv.PDK);
netlist_vout_probe = netlist_soft_cell_gen(vout_probe, netlist_top, dump);
netlist_vin = netlist_soft_cell_gen(vin, netlist_top, dump);
netlist_vref = netlist_soft_cell_gen(vref, netlist_top, dump);

% set vin = vdd
Sp.VDD_net = vin.dst_blocks{1}.net;
Mv.VDD_net = vin.dst_blocks{1}.net;

netlist_1 = netlist_soft_cell_gen(Mv, netlist_top, dump);
netlist_2 = netlist_soft_cell_gen(Sp, netlist_top, dump);
netlist_3 = netlist_soft_cell_gen(beta, netlist_top, dump);
netlist_4 = netlist_soft_cell_gen(Co, netlist_top, dump);
subckts = {netlist_1; netlist_2; netlist_3; netlist_4};

[ocn0, net0, data0_mag, data0_phase] = ocn_plot_gain_mag_phase(Sp.src_blocks{2}.net, Co.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn1, net1, data1] = ocn_extract_oppoint("gm", "M0", Sp, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_oppoint("gds", "M0", Sp, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_caps(Sp, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase_d2s(Mv.src_blocks{1}.net, Mv.src_blocks{2}.net, "Mv_vs", netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("Mv_vs", Mv.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_loopgain_mag_phase(Mv, 1, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_caps(Mv, netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_oppoint("gm", "M0", Mv, netlist_top, dump);
[ocn9, net9, data9] = ocn_extract_oppoint("gm", "B0", Mv, netlist_top, dump);
% [ocn10, net10, data10] = ocn_plot_net_tran_response(tstep, t_stop, Co.dst_blocks{1}.net, 0, netlist_top, dump);
% [ocn11, net11, data11] = ocn_plot_net_tran_response(tstep, t_stop, Sp.src_blocks{2}.net, 0, netlist_top, dump);
[ocn12, net12, data12_mag, data12_phase] = ocn_plot_gain_mag_phase(Sp.src_blocks{1}.net, Co.dst_blocks{1}.net, 0, netlist_top, dump);
    
% produce shellscript
netlist_cell = {net0; net1; net2; net3; net4; net5; net6; net7; net8; net9; net12};
ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn9; ocn12};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
if netlist_only
    files_cell = [subckts; unique(string(netlist_cell)); unique(string(ocn_cell)); {myshellscript}];
    ssh_upload(files_cell, "gamma2", "~/analog_automation/netlist");
    close_system(mymodel, 0); return; 
end

try
    % download files from server (requires password-less SSH)
    system("scp gamma2:~/analog_automation/netlist/*.txt " + dump);
catch
    fprintf("Downloading files from SSH failed!\n")
end

%% plotting comparison
[net_mag, net_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data0_mag), fullfile(dump, data0_phase), 0);
[L_net_mag, L_net_phase, Ls] = post_plot_gain_mag_phase(fullfile(dump, data6_mag), fullfile(dump, data6_phase), 0);
[solo_mag, solo_phase, solo_s] = post_plot_gain_mag_phase(fullfile(dump, data12_mag), fullfile(dump, data12_phase), 0);

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);
Lw = 2.*pi.*Ls;
Lslog = log10(Ls);
solo_w = 2.*pi.*solo_s;
solo_slog = log10(solo_s);

%% back-annotation
% extract simulation parameters
[Cin_Mv, Cout_Mv, Cs_Mv] = post_extract_caps(fullfile(dump, data7));
gm_Mv = post_extract_oppoint(fullfile(dump, data8));
gain_Mv = post_extract_DC_gain(fullfile(dump, data4_mag));
Rs_Mv = gain_Mv/gm_Mv;
gm_buffer_Mv = post_extract_oppoint(fullfile(dump, data9));
gain_buffer_Mv = post_extract_DC_gain(fullfile(dump, data5_mag));
Rout_Mv = gain_buffer_Mv/gm_buffer_Mv;

[Cin_Sp, Cout_Sp] = post_extract_caps(fullfile(dump, data3));
gm_Sp = post_extract_oppoint(fullfile(dump, data1));
gds_Sp = post_extract_oppoint(fullfile(dump, data2));
% Rout_Sp = post_extract_DC_gain(fullfile(dump, data12_mag))/gm_Sp;
% gds_Sp = 1/Rout_Sp;

% back-annotate soft cells
Sp.backannotate_Gpo(gm_Sp);
Sp.backannotate_Rpo(1/gds_Sp);
Sp.backannotate_inherent_Cin(Cin_Sp, 1);
Sp.backannotate_inherent_Cout(Cout_Sp);
Mv.backannotate_gm_OTA(gm_Mv);
Mv.backannotate_Rs(Rs_Mv);
Mv.backannotate_Rout(Rout_Mv);
Mv.backannotate_gm_buffer(gm_buffer_Mv);
Mv.backannotate_inherent_Cin(Cin_Mv, 2);
Mv.backannotate_inherent_Cout(Cout_Mv);
Mv.backannotate_Cs(Cs_Mv);

% re-evaluate bode function
Hold = H; Lold = L;
[H, L] = connect_route_with_openloop({beta, Co, Mv, Sp}, Sp, 2, Co, 1, Mv.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% evaluate solo bode function
H_solo = connect_route({Sp, Co}, Sp, 1, Co, 1);

% get phase margin
[~, PM, ~, omega_pm] = margin(L_tf);
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

[model_mag, model_phase, ~] = bode(H, w);
model_mag = 20.*log10(model_mag);
[L_model_mag, L_model_phase, ~] = bode(L, Lw);
L_model_mag = 20.*log10(L_model_mag);

[old_model_mag, old_model_phase, ~] = bode(Hold, w);
old_model_mag = 20.*log10(old_model_mag);
[old_L_model_mag, old_L_model_phase, ~] = bode(Lold, Lw);
old_L_model_mag = 20.*log10(old_L_model_mag);

[solo_model_mag, solo_model_phase, ~] = bode(H_solo, solo_w);
solo_model_mag = 20.*log10(solo_model_mag);

% % plot figure
% figure()
% title("(Original) Line Response: Netlist vs. Model")
% hold on
% yyaxis left
% plot(slog, squeeze(old_model_mag));
% plot(slog, net_mag);
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog, squeeze(old_model_phase));
% plot(slog, net_phase);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
% hold off
% 
% % plot figure
% figure()
% title("(Original) Loop Response: Netlist vs. Model")
% hold on
% yyaxis left
% plot(Lslog, squeeze(old_L_model_mag));
% plot(Lslog, L_net_mag);
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(Lslog, squeeze(old_L_model_phase));
% plot(Lslog, L_net_phase);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
% hold off

% plot figure
figure()
title("Mv Response: Netlist vs. Model")
hold on
yyaxis left
plot(solo_slog, squeeze(solo_model_mag));
plot(solo_slog, solo_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(solo_slog, squeeze(solo_model_phase));
plot(solo_slog, solo_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

% plot figure
figure()
title("Mv Response: Netlist vs. Model")
hold on
yyaxis left
plot(Lslog, squeeze(L_model_mag));
plot(Lslog, L_net_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(Lslog, squeeze(L_model_phase));
plot(Lslog, L_net_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

% plot figure
figure()
title("(New) Line Response: Netlist vs. Model")
hold on
yyaxis left
plot(slog, squeeze(model_mag));
plot(slog, net_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(model_phase));
plot(slog, net_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

% plot figure
figure()
title("(New) Loop Response: Netlist vs. Model")
hold on
yyaxis left
plot(Lslog, squeeze(L_model_mag));
plot(Lslog, L_net_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(Lslog, squeeze(L_model_phase));
plot(Lslog, L_net_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

% plot figure
figure()
title("Line Response: Before vs. After Back-annotation")
hold on
yyaxis left
plot(slog, squeeze(old_model_mag));
plot(slog, squeeze(model_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(old_model_phase));
plot(slog, squeeze(model_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Gain Before', 'Gain After', 'Phase Before', 'Phase After');
hold off

% plot figure
figure()
title("Loop Response: Netlist vs. Model")
hold on
yyaxis left
plot(Lslog, squeeze(old_L_model_mag));
plot(Lslog, squeeze(L_model_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(Lslog, squeeze(old_L_model_phase));
plot(Lslog, squeeze(L_model_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Gain Before', 'Gain After', 'Phase Before', 'Phase After');
hold off

%% close simulink model
close_system(mymodel, 0); return

%% run Simulink time-domain simulation & retrieve results
add_block('simulink/Math Operations/Sum', mymodel + "/Load Dumper");
set_param(mymodel + "/Load Dumper", 'Inputs', "|+-");
add_block('simulink/Sources/Pulse Generator', mymodel + "/iLD");
set_param(mymodel + "/iLD", 'PulseType', 'Time based');
set_param(mymodel + "/iLD", 'TimeSource', 'Use simulation time');
set_param(mymodel + "/iLD", 'Period', num2str(1/(input_freq)));
set_param(mymodel + "/iLD", 'PulseWidth', '50');
set_param(mymodel + "/iLD", 'Amplitude', num2str(amplitude));
delete_line(mymodel, "Sp/1", "Co/1");
delete_line(mymodel, "vin/1", "vin_probe/1");
add_line(mymodel, "Sp/1", "Load Dumper/1");
add_line(mymodel, "iLD/1", "Load Dumper/2");
add_line(mymodel, "Load Dumper/1", "Co/1");
add_line(mymodel, "iLD/1", "vin_probe/1");
Simulink.BlockDiagram.arrangeSystem(mymodel);

% run simulink simulation
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% out1 = sim(mymodel, 'StopTime', num2str(t_stop));
% [vout_tran, tvout] = post_plot_tran_response(fullfile(dump, data10), 0);
% [vin_tran, tvin] = post_plot_tran_response(fullfile(dump, data11), 0);

figure()
title("Transient Response: Vin")
hold on
plot(out1.tout, out1.vin_probe);
%plot(tvin, vin_tran);
ylabel("Signal (V)");
xlabel("Time (s)");
%legend('Simulink', 'Netlist');
xlim([out1.tout(19900), out1.tout(end)]);
hold off

figure()
title("Transient Response: Vout")
hold on
plot(out1.tout, out1.vout_probe);
%plot(tvout, vout_tran);
ylabel("Signal (V)");
xlabel("Time (s)");
%legend('Simulink', 'Netlist');
xlim([out1.tout(19900), out1.tout(end)]);
hold off

% figure()
% title("Simulink Results - Zoomed In")
% hold on
% yyaxis left
% plot(out1.tout, out1.vin_probe);
% ylabel("Input (V)");
% ylim([vin_probe.VICM - amplitude, vin_probe.VICM + amplitude]);
% yyaxis right
% plot(out1.tout, out1.vout_probe);
% ylabel("Output (V)");
% xlabel("Time (s)");
% ylim([vocm - max(abs(out1.vout_probe)), vocm + max(abs(out1.vout_probe))]);
% hold off

%% close simulink model
close_system(mymodel, 0);
