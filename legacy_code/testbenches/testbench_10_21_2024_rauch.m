%% 10.21.2024
% Testing rauch filter generator

clear; clc; 

% set path
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project'

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\rauch";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
amplitude = 1e-3; % transient sinusoidal amplitude
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', input_freq, amplitude, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);

% create soft cells
Av = AvClass("Av", 100, 10e6, 10e-12, 20e-12, mymodel);
Av.set_VOCM(2.5);

% specify filter type
tag = "HPF";

if matches(tag, "LPF")
    sum_inner = feedback_route_RC("sum_inner", "-", 114e3, 0, Inf, 10e-12, 0, 0, Av, 1, Av, 1, {Av}, mymodel);
    sum_outer = feedback_route_RC_loaded("sum_outer", "-", 227e3, 0, 227e3, 0, Inf, 39.2e-12, sine1, 1, Av, 1, sum_inner, 1, {sum_inner, Av}, mymodel);
end

if matches(tag, "BPF")
    sum_inner = feedback_route_RC("sum_inner", "-", Inf, 20e-12, 223e3, 0, 0, 0, Av, 1, Av, 1, {Av}, mymodel);
    sum_outer = feedback_route_RC_loaded("sum_outer", "-", 159e3, 0, Inf, 20e-12, 398e3, 0, sine1, 1, Av, 1, sum_inner, 1, {sum_inner, Av}, mymodel);
end

if matches(tag, "HPF")
    sum_inner = feedback_route_RC("sum_inner", "-", Inf, 15e-12, 446e3, 0, 0, 0, Av, 1, Av, 1, {Av}, mymodel);
    sum_outer = feedback_route_RC_loaded("sum_outer", "-", Inf, 15e-12, Inf, 15e-12, 101e3, 0, sine1, 1, Av, 1, sum_inner, 1, {sum_inner, Av}, mymodel);
end

Av.tf.Numerator = 1e12;
Av.tf.Denominator = 1;

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Av, 1, sig_out, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, Av.tf.OutputName);
% [H, L] = connect_route_with_openloop({Av, sum_inner}, sum_inner, 1, Av, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');
% figure()
% l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');
% close_system(mymodel, 0); return; 

%% netlist automation
dump = dump + "\" + tag;

% create netlist
netlist_top = netlist_top_level_gen(5, 0, dump);
netlist_sine = netlist_soft_cell_gen(sine1, netlist_top, dump);
netlist_load = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_Av1 = netlist_soft_cell_gen(Av, netlist_top, dump);
netlist_sum1 = netlist_soft_cell_gen(sum_inner, netlist_top, dump);
netlist_sum2 = netlist_soft_cell_gen(sum_outer, netlist_top, dump);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av, 1, 1, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_outer.src_blocks{1}.net, Av.dst_blocks{1}.net, netlist_top, dump);
% [ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_inner.src_blocks{1}.net, Av.dst_blocks{1}.net, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum_inner, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Av, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase(sum_inner.dst_blocks{1}.net, "Av_vs", netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_caps(Av, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("Av_vs", Av.dst_blocks{1}.net, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_oppoint("gm_buffer", Av, netlist_top, dump);
nets = {net1, net2, net3, net4, net5, net6, net7};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7};

% produce shellscript
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);
% close_system(mymodel, 0); return; 

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));
[loopgain_mag, loopgain_phase, loop_s] = post_plot_gain_mag_phase(fullfile(dump, data2_mag), fullfile(dump, data2_phase));

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);
loop_w = 2.*pi.*loop_s;
loop_slog = log10(loop_s);

[sim_mag, sim_phase, ~] = bode(H, w);
sim_mag = 20.*log10(sim_mag);

[sim_mag_loop, sim_phase_loop, ~] = bode(L, loop_w);
sim_mag_loop = 20.*log10(sim_mag_loop);

figure()
title("Netlist vs. Model Original (Open-Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(sim_mag_loop));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(sim_phase_loop));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Netlist vs. Model Original (Closed-Loop)")
hold on
yyaxis left
plot(slog, gain_mag);
plot(slog, squeeze(sim_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(sim_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% back-annotation
% extract parameters from spectre simulation
gm_Av = post_extract_oppoint(fullfile(dump, data3));
gain_Av = post_extract_DC_gain(fullfile(dump, data4_mag));
gm_buffer_Av = post_extract_oppoint(fullfile(dump, data7));
gain_Av_buffer = post_extract_DC_gain(fullfile(dump, data6_mag));
Rs_Av = gain_Av/gm_Av;
Rout_Av = gain_Av_buffer/gm_buffer_Av;
[Cin_Av, Cout_Av, Cs_Av] = post_extract_caps(fullfile(dump, data5));

% call back-annotation functions
Av.backannotate_gm_OTA(gm_Av);
Av.backannotate_Rs(Rs_Av);
Av.backannotate_inherent_Cin(Cin_Av);
Av.backannotate_Cs(Cs_Av);
Av.backannotate_inherent_Cout(Cout_Av);
% Av.backannotate_gm_buffer(gm_buffer_Av);
% Av.backannotate_Rout(1e3);

% reroute system
% complete tf routing
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, Av.tf.OutputName);
% [H, L] = connect_route_with_openloop({Av, sum_inner}, sum_inner, 1, Av, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');
% figure()
% l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');

%% plotting comparison - after back-annotation

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);
loop_w = 2.*pi.*loop_s;
loop_slog = log10(loop_s);

[sim_mag, sim_phase, ~] = bode(H, w);
sim_mag = 20.*log10(sim_mag);

[sim_mag_loop, sim_phase_loop, ~] = bode(L, loop_w);
sim_mag_loop = 20.*log10(sim_mag_loop);

figure()
title("Netlist vs. Model Back-annotated (Open-Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(sim_mag_loop));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(sim_phase_loop));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Netlist vs. Model Back-annotated (Closed-Loop)")
hold on
yyaxis left
plot(slog, gain_mag);
plot(slog, squeeze(sim_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(sim_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

% close simulink environment
close_system(mymodel, 0);
