%% 3.5.2025
% Testing new V->V integrator blocks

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

%% specifications
netlist_only = 0;
differential = 1;
VCM = 0.9;
K = 1.8473e+07;
CL = 10e-12;
Cs = 5e-12;
GBW = 10e6;
Av_min = 200;
Cideal = 10e-12;

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', 10e3, 1e-3, VCM, "voltage", mymodel);
sig_in = IVSink('sig_in', 'voltage', differential, 0, mymodel);
sig_out1 = IVSink('sig_out1', 'voltage', differential, CL, mymodel);
sig_out2 = IVSink('sig_out2', 'voltage', differential, CL, mymodel);

% integrators
integ = integVVClass("integ", -K, Cideal, Av_min, GBW, Cs, CL, differential, mymodel);
if differential
    integ.set_VOCM(VCM);
end

% compare with Av-based integrator
Av = AvClass("Av", -Av_min, GBW, Cs, Cideal + CL, 0, 0, differential, mymodel);
Av.set_VOCM(VCM);
sum_inner = feedback_route_RC("sum_inner", "+", 1/(K*Cideal), 0, Inf, Cideal, 0, 0, Av, 1, Av, 1, {Av}, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, integ, 1, mymodel);
series_route(sine1, 1, sum_inner, 1, mymodel);
series_route(integ, 1, sig_out1, 1, mymodel);
series_route(Av, 1, sig_out2, 1, mymodel);

% complete tf routing
H1_orig = connect_route({integ}, integ, 1, integ, 1);
H2_orig = connect_route({Av, sum_inner}, sum_inner, 1, Av, 1);

%% netlist automation
% create netlist
netlist_top = netlist_top_level_gen(integ.VDD, 0, dump, integ.PDK);
netlist_sine = netlist_soft_cell_gen(sine1, netlist_top, differential, dump);
netlist_integ = netlist_soft_cell_gen(integ, netlist_top, differential, dump);
netlist_Av = netlist_soft_cell_gen(Av, netlist_top, differential, dump);
netlist_sum_inner = netlist_soft_cell_gen(sum_inner, netlist_top, differential, dump);
netlist_load1 = netlist_soft_cell_gen(sig_out1, netlist_top, differential, dump);
netlist_load2 = netlist_soft_cell_gen(sig_out2, netlist_top, differential, dump);
if differential
    netlist_cmfb1 = netlist_cmfb_gen(netlist_top, integ, 1, integ.dst_blocks{1}.net, 1, dump);
    netlist_cmfb2 = netlist_cmfb_gen(netlist_top, Av, 1, Av.dst_blocks{1}.net, 1, dump);
end

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(integ.src_blocks{1}.net, integ.dst_blocks{1}.net, differential, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_oppoint("gm", integ, netlist_top, dump);
[ocn3, net3, data3_mag, data3_phase] = ocn_plot_gain_mag_phase("integ_vx", "integ_vs", differential, netlist_top, dump);
% [ocn4, net4, data4] = ocn_extract_oppoint("gm_buffer", integ, netlist_top, dump);
% [ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("integ_vs", integ.dst_blocks{1}.net, differential, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_caps(integ, netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase(sum_inner.src_blocks{1}.net, Av.dst_blocks{1}.net, differential, netlist_top, dump);
[ocn6, net6, data6] = ocn_extract_oppoint("gm", Av, netlist_top, dump);
[ocn7, net7, data7_mag, data7_phase] = ocn_plot_gain_mag_phase(Av.src_blocks{1}.net, "Av_vs", differential, netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_caps(Av, netlist_top, dump);

% produce shellscript
nets = {net1, net2, net3, net4, net5, net6, net7, net8};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8};
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);
if netlist_only
    close_system(mymodel, 0); return;
end

clear net* ocn*

%% back-annotation
% extract parameters from spectre simulation
gm_net1 = post_extract_oppoint(fullfile(dump, data2));
gain_net1 = post_extract_DC_gain(fullfile(dump, data3_mag));
Rs_net1 = gain_net1/gm_net1;
[Cin_net1, Cout_net1, Cs_net1] = post_extract_caps(fullfile(dump, data4));
gm_net2 = post_extract_oppoint(fullfile(dump, data6));
gain_net2 = post_extract_DC_gain(fullfile(dump, data7_mag));
Rs_net2 = gain_net2/gm_net2;
[Cin_net2, Cout_net2, Cs_net2] = post_extract_caps(fullfile(dump, data8));

% call back-annotation functions
integ.backannotate_gm_OTA(gm_net1);
integ.backannotate_Rs(Rs_net1);
integ.backannotate_inherent_Cin(Cin_net1);
integ.backannotate_Cs(Cs_net1);
integ.backannotate_inherent_Cout(Cout_net1);
Av.backannotate_gm_OTA(-gm_net2);
Av.backannotate_Rs(Rs_net2);
Av.backannotate_inherent_Cin(Cin_net2);
Av.backannotate_Cs(Cs_net2);
Av.backannotate_inherent_Cout(Cout_net2);

% reroute transfer function
H1 = connect_route({integ}, integ, 1, integ, 1);
[Hb, Ha] = ss2tf(H1.A, H1.B, H1.C, H1.D);
H_tf_anno1 = tf(Hb, Ha);

H2 = connect_route({Av, sum_inner}, sum_inner, 1, Av, 1);
[Hb, Ha] = ss2tf(H2.A, H2.B, H2.C, H2.D);
H_tf_anno2 = tf(Hb, Ha);

%% plotting comparison - integ/diff
[gain_mag1, gain_phase1, s1] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));
w1 = 2.*pi.*s1;
slog1 = log10(s1);
[model_mag1, model_phase1, ~] = bode(H1, w1);
model_mag1 = 20.*log10(model_mag1);

figure()
title("Integ/Diff-Based Integrator")
hold on
yyaxis left
plot(slog1, gain_mag1);
plot(slog1, squeeze(model_mag1));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog1, gain_phase1);
plot(slog1, squeeze(model_phase1));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% plotting comparison - Av 
[gain_mag2, gain_phase2, s2] = post_plot_gain_mag_phase(fullfile(dump, data5_mag), fullfile(dump, data5_phase));
w2 = 2.*pi.*s2;
slog2 = log10(s2);
[model_mag2, model_phase2, ~] = bode(H2, w2);
model_mag2 = 20.*log10(model_mag2);

figure()
title("Av-Based Integrator")
hold on
yyaxis left
plot(slog2, gain_mag2);
plot(slog2, squeeze(model_mag2));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog2, gain_phase2);
plot(slog2, squeeze(model_phase2));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% compare implementations
figure()
title("Annotated Model Comparison (Closed-Loop)")
hold on
yyaxis left
plot(slog1, squeeze(model_mag1));
plot(slog2, squeeze(model_mag2));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog1, squeeze(model_phase1));
plot(slog2, squeeze(model_phase2));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
hold off

figure()
title("Netlist Comparison (Closed-Loop)")
hold on
yyaxis left
plot(slog1, gain_mag1);
plot(slog2, gain_mag2);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog1, gain_phase1);
plot(slog2, gain_phase2);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Integ/Diff Gain', 'Av Gain', 'Integ/Diff Phase', 'Av Phase');
hold off

% close simulink model
close_system(mymodel, 0);