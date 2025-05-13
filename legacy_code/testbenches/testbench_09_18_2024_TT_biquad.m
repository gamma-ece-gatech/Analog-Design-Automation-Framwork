%% 09.29.2024
% Testing sumblk implementation in feedback loop

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', input_freq, 1e-3, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 0, mymodel);

% create soft cells
% NOTE: we are using Cs = 10pF this time due to large CL = 45pF!
Av1 = AvClass("Av1", 100, 10e6, 10e-12, 40e-12, mymodel);
Av2 = AvClass("Av2", 100, 10e6, 10e-12, 40e-12, mymodel);
Av1.set_VOCM(2.5);
Av2.set_VOCM(2.5);

% create RC feedback network
sum1 = feedback_route_RC("sum1", "-", 50e3, 0, 50e3, 40e-12, sine1, 1, Av1, 1, Av1, 1, {Av1}, mymodel);
sum2 = feedback_route_RC("sum2", "-", 50e3/0.7, 0, Inf, 40e-12, Av1, 1, Av2, 1, Av2, 1, {Av2}, mymodel);
sum1.add_arm("-", 50e3/0.7, 0, Av2, 1);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Av2, 1, sig_out, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({sum1, sum2, Av1, Av2}, sum1, 1, Av2, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

%% netlist automation
dump = dump + "\TT_biquad";

% create netlist
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 0, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_Av2 = netlist_soft_cell_gen(Av2, netlist_top, dump);
netlist_sum1 = netlist_soft_cell_gen(sum1, netlist_top, dump);
netlist_sum2 = netlist_soft_cell_gen(sum2, netlist_top, dump);
netlist_sumblk_route(netlist_top, sum1, {["input", ""], ["Av1", "vout"], ["output", ""]}, ["Av1", "vin"]);
netlist_sumblk_route(netlist_top, sum2, {["Av1", "sum1_vin2"], ["output", ""]}, ["Av2", "vin"]);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av1, "sum1_vin2", 1, dump);
netlist_cmfb2 = netlist_cmfb_gen(netlist_top, Av2, "vout", 1, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase("vin", "vout", netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase("sum2", netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", "Av1", netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", "Av2", netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("sum1_vout", "sum1_vin2", netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("sum2_vout", "vout", netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_BW_fnd_GBW("vin", "vout", netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_loop_BW_fnd_GBW("sum2", netlist_top, dump);
[ocn10, net10, data10] = ocn_extract_caps(Av1, netlist_top, dump);
[ocn11, net11, data11] = ocn_extract_caps(Av2, netlist_top, dump);
nets = {net1, net2, net3, net4, net5, net6, net7, net8, net10, net11};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8, ocn10, ocn11};

% produce shellscript
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

%% back-annotation
gm_Av1 = post_extract_oppoint(fullfile(dump, data3));
gm_Av2 = post_extract_oppoint(fullfile(dump, data4));

gain_Av1 = post_extract_DC_gain(fullfile(dump, data5_mag));
gain_Av2 = post_extract_DC_gain(fullfile(dump, data6_mag));

Rs_Av1 = gain_Av1/gm_Av1;
Rs_Av2 = gain_Av2/gm_Av2;

[Cin_Av1, Cout_Av1, Cs_Av1] = post_extract_caps(fullfile(dump, data10));
[Cin_Av2, Cout_Av2, Cs_Av2] = post_extract_caps(fullfile(dump, data11));

% call back-annotation functions
Av1.backannotate_gm_OTA(gm_Av1);
Av2.backannotate_gm_OTA(gm_Av2);
Av1.backannotate_Rs(Rs_Av1);
Av2.backannotate_Rs(Rs_Av2);
Av1.backannotate_inherent_Cin(Cin_Av1);
Av1.backannotate_inherent_Cout(Cout_Av1);
Av1.backannotate_Cs(Cs_Av1);
Av2.backannotate_inherent_Cin(Cin_Av2);
Av2.backannotate_inherent_Cout(Cout_Av2);
Av2.backannotate_Cs(Cs_Av2);

% reroute system
% complete tf routing
[H, L] = connect_route_with_openloop({sum1, sum2, Av1, Av2}, sum1, 1, Av2, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);
% view frequency-domain response using bode plots
% figure()
% lpost = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');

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

% get model parameters
dcgain_dB_netlist = gain_mag(1);
[BW_netlist, ~, ~] = post_extract_BW_fnd_GBW(fullfile(dump, data7));
openloop_dcgain_dB_netlist = loopgain_mag(1);
[openloop_BW_netlist, openloop_fnd_netlist, openloop_GBW_netlist] = post_extract_BW_fnd_GBW(fullfile(dump, data8));

dcgain_dB_model = 20*log10(dcgain(H));
openloop_dcgain_dB_model = 20*log10(-dcgain(L));
BW_model = bandwidth(H)/2/pi;
openloop_GBW = getGainCrossover(L, 1)/2/pi;

figure()
title("Netlist vs. Model Comparison (Open-Loop)")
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
title("Netlist vs. Model Comparison (Closed-Loop)")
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
