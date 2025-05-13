%% 3.15.2024
% Testing rauch filter generator using integ/diff/sumblks only

clear; clc; 

% set path
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project'

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% control panel
netlist_only = 0; 
ph_offset = 0;
tag = "LPF";
BW = 100e3;
G = 20;
Q = 0.7;
GBW = 10e6;
CL = 10e-12;

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', 10e3, 1e-3, 0.9, "voltage", mymodel);
sig_in = IVSink('sig_in', 'voltage', 0, 0, mymodel);
sig_out = IVSink('sig_out', 'voltage', 0, CL, mymodel);

% generate rauch filter
[~, ~, soft_cell_array] = generate_rauch_filter_2(BW, G, Q, GBW, tag, sine1, 1, sig_out, 1, mymodel);
sum_loaded = soft_cell_array{1};
core = soft_cell_array{2};

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(core, 1, sig_out, 1, mymodel);

% reroute testbench for input/output blocks
[H, L] = connect_route_with_openloop(soft_cell_array, sum_loaded, 1, core, 1, sum_loaded.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf_orig = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf_orig = tf(Lb, La);

%% netlist automation
% create netlist
netlist_top = netlist_top_level_gen(1.8, 0, dump, core.PDK);
netlist_sine = netlist_soft_cell_gen(sine1, netlist_top, 0, dump);
netlist_load = netlist_soft_cell_gen(sig_out, netlist_top, 0, dump);
netlist_core = netlist_soft_cell_gen(core, netlist_top, 0, dump);
netlist_sum_loaded = netlist_soft_cell_gen(sum_loaded, netlist_top, 0, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_loaded.src_blocks{1}.net, core.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum_loaded, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", core, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase(sum_loaded.dst_blocks{1}.net, "core_vs", 0, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_caps(core, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("core_vs", core.dst_blocks{1}.net, 0, netlist_top, dump);

% produce shellscript
if netlist_only
    nets = {net1, net2, net3, net4, net5, net6};
    oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6};
    myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);
    close_system(mymodel, 0); return;
end

clear net* ocn*

%% back-annotation
% extract parameters from spectre simulation
gm_netlist = post_extract_oppoint(fullfile(dump, data3));
gain_netlist = post_extract_DC_gain(fullfile(dump, data4_mag));
Rs_netlist = gain_netlist/gm_netlist;
[Cin_netlist, Cout_netlist, Cs_netlist] = post_extract_caps(fullfile(dump, data5));

% call back-annotation functions
core.backannotate_gm_OTA(gm_netlist);
core.backannotate_Rs(Rs_netlist);
core.backannotate_inherent_Cin(Cin_netlist);
core.backannotate_Cs(Cs_netlist);
core.backannotate_inherent_Cout(Cout_netlist);

% reroute transfer function
[H, L] = connect_route_with_openloop({sum_loaded, core}, sum_loaded, 1, core, 1, sum_loaded.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));
[loopgain_mag, loopgain_phase, loop_s] = post_plot_gain_mag_phase(fullfile(dump, data2_mag), fullfile(dump, data2_phase));

w = 2.*pi.*s;
slog = log10(s);
loop_w = 2.*pi.*loop_s;
loop_slog = log10(loop_s);

[model_mag, model_phase, ~] = bode(H, w);
model_mag = 20.*log10(model_mag);

[model_mag_loop, model_phase_loop, ~] = bode(L, loop_w);
model_mag_loop = 20.*log10(model_mag_loop);

figure()
title("Netlist vs. Model (Open-Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(model_mag_loop));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(model_phase_loop) - ph_offset);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Netlist vs. Model (Closed-Loop)")
hold on
yyaxis left
plot(slog, gain_mag);
plot(slog, squeeze(model_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(model_phase) - ph_offset);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

% close simulink model
close_system(mymodel, 0);