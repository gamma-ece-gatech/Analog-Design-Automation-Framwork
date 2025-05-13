%% 3.14.2024
% Testing rauch filter generator using integ/diff/sumblks and comparing
% that to the op-amp implementation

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
ph_offset1 = 0;
ph_offset2 = 0;
tag = "LPF";
differential = 1;
BW = 100e3;
G = 1;
Q = 0.7;
GBW = 10e6;
CL = 10e-12;

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', 10e3, 1e-3, 0.9, "voltage", mymodel);
sig_in = IVSink('sig_in', 'voltage', differential, 0, mymodel);
sig_out1 = IVSink('sig_out1', 'voltage', differential, CL, mymodel);
sig_out2 = IVSink('sig_out2', 'voltage', differential, CL, mymodel);

% generate rauch filters
[~, ~, soft_cell_array1] = generate_rauch_filter_2(BW, G, Q, GBW, tag, differential, sine1, 1, sig_out1, 1, mymodel);
sum_loaded = soft_cell_array1{1};
core = soft_cell_array1{2};

[~, ~, soft_cell_array2] = generate_rauch_filter(BW, G, Q, GBW, tag, sine1, 1, sig_out2, 1, mymodel);
sum_outer = soft_cell_array2{1};
sum_inner = soft_cell_array2{2};
Av = soft_cell_array2{3};

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(core, 1, sig_out1, 1, mymodel);
series_route(Av, 1, sig_out2, 1, mymodel);

% complete tf routing
[H1_orig, L1_orig] = connect_route_with_openloop({sum_loaded, core}, sum_loaded, 1, core, 1, sum_loaded.tf.OutputName);
[Hb, Ha] = ss2tf(H1_orig.A, H1_orig.B, H1_orig.C, H1_orig.D);
H_tf_orig1 = tf(Hb, Ha);
[Lb, La] = ss2tf(L1_orig.A, L1_orig.B, L1_orig.C, L1_orig.D);
L_tf_orig1 = tf(Lb, La);

[H2_orig, L2_orig] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, sum_outer.tf.OutputName);
[Hb, Ha] = ss2tf(H2_orig.A, H2_orig.B, H2_orig.C, H2_orig.D);
H_tf_orig2 = tf(Hb, Ha);
[Lb, La] = ss2tf(L2_orig.A, L2_orig.B, L2_orig.C, L2_orig.D);
L_tf_orig2 = tf(Lb, La);

%% netlist automation
% create netlist
netlist_top = netlist_top_level_gen(1.8, 0, dump, core.PDK);
netlist_sine = netlist_soft_cell_gen(sine1, netlist_top, differential, dump);
netlist_load1 = netlist_soft_cell_gen(sig_out1, netlist_top, differential, dump);
netlist_load2 = netlist_soft_cell_gen(sig_out2, netlist_top, differential, dump);
netlist_core = netlist_soft_cell_gen(core, netlist_top, differential, dump);
netlist_sum_loaded = netlist_soft_cell_gen(sum_loaded, netlist_top, differential, dump);
if differential
    netlist_cmfb1 = netlist_cmfb_gen(netlist_top, core, 1, core.dst_blocks{1}.net, 1, dump);
end
netlist_net2 = netlist_soft_cell_gen(Av, netlist_top, 1, dump);
netlist_sum1 = netlist_soft_cell_gen(sum_inner, netlist_top, 1, dump);
netlist_sum2 = netlist_soft_cell_gen(sum_outer, netlist_top, 1, dump);
netlist_cmfb2 = netlist_cmfb_gen(netlist_top, Av, 1, Av.dst_blocks{1}.net, 1, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_loaded.src_blocks{1}.net, core.dst_blocks{1}.net, differential, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum_loaded, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", core, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase(sum_loaded.dst_blocks{1}.net, "core_vs", differential, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_caps(core, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("core_vs", core.dst_blocks{1}.net, differential, netlist_top, dump);
[ocn7, net7, data7_mag, data7_phase] = ocn_plot_gain_mag_phase(sum_outer.src_blocks{1}.net, Av.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn8, net8, data8_mag, data8_phase] = ocn_plot_loopgain_mag_phase(sum_outer, 1, netlist_top, dump);
[ocn9, net9, data9] = ocn_extract_oppoint("gm", Av, netlist_top, dump);
[ocn10, net10, data10_mag, data10_phase] = ocn_plot_gain_mag_phase(sum_inner.dst_blocks{1}.net, "Av_vs", 1, netlist_top, dump);
[ocn11, net11, data11] = ocn_extract_caps(Av, netlist_top, dump);
[ocn12, net12, data12_mag, data12_phase] = ocn_plot_gain_mag_phase("Av_vs", Av.dst_blocks{1}.net, 1, netlist_top, dump);

% produce shellscript
if netlist_only
    nets = {net1, net2, net3, net4, net5, net6, net7, net8, net9, net10, net11, net12};
    oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8, ocn9, ocn10, ocn11, ocn12};
    myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);
    close_system(mymodel, 0); return;
end

clear net* ocn*

%% back-annotation
% extract parameters from spectre simulation
gm_net1 = post_extract_oppoint(fullfile(dump, data3));
gain_net1 = post_extract_DC_gain(fullfile(dump, data4_mag));
Rs_net1 = gain_net1/gm_net1;
[Cin_net1, Cout_net1, Cs_net1] = post_extract_caps(fullfile(dump, data5));
gm_net2 = post_extract_oppoint(fullfile(dump, data9));
gain_net2 = post_extract_DC_gain(fullfile(dump, data10_mag));
Rs_net2 = gain_net2/gm_net2;
[Cin_net2, Cout_net2, Cs_net2] = post_extract_caps(fullfile(dump, data11));

% call back-annotation functions
core.backannotate_gm_OTA(gm_net1);
core.backannotate_Rs(Rs_net1);
core.backannotate_inherent_Cin(Cin_net1);
core.backannotate_Cs(Cs_net1);
core.backannotate_inherent_Cout(Cout_net1);
Av.backannotate_gm_OTA(-gm_net2);
Av.backannotate_Rs(Rs_net2);
Av.backannotate_inherent_Cin(Cin_net2);
Av.backannotate_Cs(Cs_net2);
Av.backannotate_inherent_Cout(Cout_net2);

% reroute transfer function
[H1, L1] = connect_route_with_openloop({sum_loaded, core}, sum_loaded, 1, core, 1, sum_loaded.tf.OutputName);
[Hb, Ha] = ss2tf(H1.A, H1.B, H1.C, H1.D);
H_tf_anno1 = tf(Hb, Ha);
[Lb, La] = ss2tf(L1.A, L1.B, L1.C, L1.D);
L_tf_anno1 = tf(Lb, La);

[H2, L2] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, sum_outer.tf.OutputName);
[Hb, Ha] = ss2tf(H2.A, H2.B, H2.C, H2.D);
H_tf_anno2 = tf(Hb, Ha);
[Lb, La] = ss2tf(L2.A, L2.B, L2.C, L2.D);
L_tf_anno2 = tf(Lb, La);

%% plotting comparison - integ/diff
[gain_mag1, gain_phase1, s1] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));
[loopgain_mag1, loopgain_phase1, loop_s1] = post_plot_gain_mag_phase(fullfile(dump, data2_mag), fullfile(dump, data2_phase));

w1 = 2.*pi.*s1;
slog1 = log10(s1);
loop_w1 = 2.*pi.*loop_s1;
loop_slog1 = log10(loop_s1);

[model_mag1, model_phase1, ~] = bode(H1, w1);
model_mag1 = 20.*log10(model_mag1);

[model_mag_loop1, model_phase_loop1, ~] = bode(L1, loop_w1);
model_mag_loop1 = 20.*log10(model_mag_loop1);

figure()
title("Integ/Diff-Based (Open-Loop)")
hold on
yyaxis left
plot(loop_slog1, loopgain_mag1);
plot(loop_slog1, squeeze(model_mag_loop1));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog1, loopgain_phase1);
plot(loop_slog1, squeeze(model_phase_loop1) - ph_offset1);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Integ/Diff-Based (Closed-Loop)")
hold on
yyaxis left
plot(slog1, gain_mag1);
plot(slog1, squeeze(model_mag1));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog1, gain_phase1);
plot(slog1, squeeze(model_phase1) - ph_offset1);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% plotting comparison - Av 
[gain_mag2, gain_phase2, s2] = post_plot_gain_mag_phase(fullfile(dump, data7_mag), fullfile(dump, data7_phase));
[loopgain_mag2, loopgain_phase2, loop_s2] = post_plot_gain_mag_phase(fullfile(dump, data8_mag), fullfile(dump, data8_phase));

w2 = 2.*pi.*s2;
slog2 = log10(s2);
loop_w2 = 2.*pi.*loop_s2;
loop_slog2 = log10(loop_s2);

[model_mag2, model_phase2, ~] = bode(H2, w2);
model_mag2 = 20.*log10(model_mag2);

[model_mag_loop2, model_phase_loop2, ~] = bode(L2, loop_w2);
model_mag_loop2 = 20.*log10(model_mag_loop2);

figure()
title("Av-Based (Open-Loop)")
hold on
yyaxis left
plot(loop_slog2, loopgain_mag2);
plot(loop_slog2, squeeze(model_mag_loop2));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog2, loopgain_phase2);
plot(loop_slog2, squeeze(model_phase_loop2) - ph_offset2);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Av-Based (Closed-Loop)")
hold on
yyaxis left
plot(slog2, gain_mag2);
plot(slog2, squeeze(model_mag2));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog2, gain_phase2);
plot(slog2, squeeze(model_phase2) - ph_offset2);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% comparing implementations : netlist & model
% original model comparison
[orig_model_mag1, orig_model_phase1, ~] = bode(H1_orig, w1);
orig_model_mag1 = 20.*log10(orig_model_mag1);
[orig_model_mag_loop1, orig_model_phase_loop1, ~] = bode(L1_orig, loop_w1);
orig_model_mag_loop1 = 20.*log10(orig_model_mag_loop1);

[orig_model_mag2, orig_model_phase2, ~] = bode(H2_orig, w2);
orig_model_mag2 = 20.*log10(orig_model_mag2);
[orig_model_mag_loop2, orig_model_phase_loop2, ~] = bode(L2_orig, loop_w2);
orig_model_mag_loop2 = 20.*log10(orig_model_mag_loop2);

% figure()
% title("Original Model Comparison (Open-Loop)")
% hold on
% yyaxis left
% plot(loop_slog1, squeeze(model_mag_loop1));
% plot(loop_slog2, squeeze(model_mag_loop2));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(loop_slog1, squeeze(model_phase_loop1) - ph_offset1);
% plot(loop_slog2, squeeze(model_phase_loop2) - ph_offset2);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
% hold off
% 
% figure()
% title("Original Model Comparison (Closed-Loop)")
% hold on
% yyaxis left
% plot(slog1, squeeze(model_mag1));
% plot(slog2, squeeze(model_mag2));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog1, squeeze(model_phase1) - ph_offset1);
% plot(slog2, squeeze(model_phase2) - ph_offset2);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
% hold off

% back-annotated model comparison
% figure()
% title("Annotated Model Comparison (Open-Loop)")
% hold on
% yyaxis left
% plot(loop_slog1, squeeze(model_mag_loop1));
% plot(loop_slog2, squeeze(model_mag_loop2));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(loop_slog1, squeeze(model_phase_loop1) - ph_offset1);
% plot(loop_slog2, squeeze(model_phase_loop2) - ph_offset2);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
% hold off
% 
% figure()
% title("Annotated Model Comparison (Closed-Loop)")
% hold on
% yyaxis left
% plot(slog1, squeeze(model_mag1));
% plot(slog2, squeeze(model_mag2));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog1, squeeze(model_phase1) - ph_offset1);
% plot(slog2, squeeze(model_phase2) - ph_offset2);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
% hold off

% netlist comparison
% figure()
% title("Netlist Comparison (Open-Loop)")
% hold on
% yyaxis left
% plot(loop_slog1, loopgain_mag1);
% plot(loop_slog2, loopgain_mag2);
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(loop_slog1, loopgain_phase1);
% plot(loop_slog2, loopgain_phase2);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
% hold off
% 
% figure()
% title("Netlist Comparison (Closed-Loop)")
% hold on
% yyaxis left
% plot(slog1, gain_mag1);
% plot(slog2, gain_mag2);
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog1, gain_phase1);
% plot(slog2, gain_phase2);
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
% hold off

% close simulink model
close_system(mymodel, 0);