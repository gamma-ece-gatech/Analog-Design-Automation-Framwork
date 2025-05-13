%% 12.11.2024
% Testing rauch filter's time-domain response with triode operation.

clear; clc; 

% set path
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project'

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\timedomain\rauch";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 50e3; % transient input frequency in Hz
amplitude = 1;
N = 10000; % number of samples
t_start = 0;
t_stop = 6/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

%% closed loop:
% assign sources and sinks
source1 = SineSource("source1", input_freq, amplitude, 0.9, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);

% generate rauch filter
[H_biquad, L_biquad, soft_cell_array] = generate_rauch_filter(50e3, 1, 0.7, 10e6, "BPF", source1, 1, sig_out, 1, mymodel);
sum_outer = soft_cell_array{1};
sum_inner = soft_cell_array{2};
Av = soft_cell_array{3};

% finish routing simulink testbench
series_route(source1, 1, sig_in, 1, mymodel);
series_route(Av, 1, sig_out, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, Av.tf.OutputName);

%% run Simulink time-domain simulation & retrieve results
% out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );
out1 = sim(mymodel, 'StopTime', num2str(t_stop));

%% netlist automation

% create netlist
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av.PDK);
netlist_source = netlist_soft_cell_gen(source1, netlist_top, dump);
netlist_load = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_Av = netlist_soft_cell_gen(Av, netlist_top, dump);
netlist_sum1 = netlist_soft_cell_gen(sum_inner, netlist_top, dump);
netlist_sum2 = netlist_soft_cell_gen(sum_outer, netlist_top, dump);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av, 1, Av.dst_blocks{1}.net, 1, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_outer.src_blocks{1}.net, Av.dst_blocks{1}.net, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum_inner, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Av, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase(sum_inner.dst_blocks{1}.net, "Av_vs", netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_caps(Av, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("Av_vs", Av.dst_blocks{1}.net, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_oppoint("gm_buffer", Av, netlist_top, dump);
[ocn8, net8, data8] = ocn_plot_net_tran_response(tstep, t_stop, Av.dst_blocks{1}.net, netlist_top, dump);
[ocn9, net9, data9] = ocn_plot_net_tran_response(tstep, t_stop, source1.dst_blocks{1}.net, netlist_top, dump);
[ocn10, net10, data10] = ocn_plot_node_tran_response(tstep, t_stop, "inst_Av.M0:d", netlist_top, dump);
[ocn11, net11, data11] = ocn_plot_node_tran_response(tstep, t_stop, "inst_Av.M1:d", netlist_top, dump);
% [ocn12, net12, data12] = ocn_extract_gain_vid_curve(Av.src_blocks{1}.net, Av.dst_blocks{1}.net, source1, 0, 0.01, 1.8, netlist_top, dump);

% organize scripts
nets = {net1, net2, net3, net4, net5, net6, net7, net8, net9, net10, net11};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8, ocn9, ocn10, ocn11};

% produce shellscript
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% close_system(mymodel, 0); return;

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

%% run Simulink time-domain simulation & retrieve results
out2 = sim(mymodel, 'StopTime', num2str(t_stop));

%% plotting comparison - after back-annotation
[sim_mag_BA, sim_phase_BA, ~] = bode(H, w);
sim_mag_BA = 20.*log10(sim_mag_BA);

[sim_mag_loop_BA, sim_phase_loop_BA, ~] = bode(L, loop_w);
sim_mag_loop_BA = 20.*log10(sim_mag_loop_BA);

%% comparing model with back-annotation
figure()
title("Spectre vs. Model (Closed Loop)")
hold on
yyaxis left
plot(slog, gain_mag);
plot(slog, squeeze(sim_mag_BA));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(sim_phase_BA));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Spectre Gain', 'Model Gain', 'Spectre Phase', 'Model Phase');
hold off

figure()
title("Spectre vs. Model (Open Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(sim_mag_loop_BA));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(sim_phase_loop_BA));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Spectre Gain', 'Model Gain', 'Spectre Phase', 'Model Phase');
hold off

%% update triode gain with back-annotation
p = [0.3661   -2.4807    6.8535   -9.4189    6.6363   -2.1654    1.1193    0.0285];
Av.backannotate_triode_gain(p);

%% run Simulink time-domain simulation with triode & retrieve results
out3 = sim(mymodel, 'StopTime', num2str(t_stop));

%% compare time-domain responses before & after back-annotation
% get time-domain waveform from simulation
[waveform_out, tout] = post_plot_tran_response(fullfile(dump, data8));
[waveform_in, tin] = post_plot_tran_response(fullfile(dump, data9));
[iinp, tinp] = post_plot_tran_response(fullfile(dump, data10));
[iinm, tinm] = post_plot_tran_response(fullfile(dump, data11));

% plot spectre simulations
figure()
title("Spectre Simulation Waveforms")
hold on
yyaxis left
plot(tin, waveform_in);
plot(tout, waveform_out);
ylabel("Voltage (V)");
yyaxis right
plot(tinp, iinp);
plot(tinm, iinm);
ylabel("Current (A)");
xlabel("Time (s)");
legend('V_{in}', 'V_{out}', 'I_{in,p}', 'I_{in,m}');
xlim([2/input_freq 4/input_freq]);
hold off

% comparison
figure();
hold on;
% plot(out1.tout, out1.sig_in);
plot(out2.tout, out2.sig_out);
plot(out3.tout, out3.sig_out);
plot(tout, waveform_out);
legend('No Triode', 'With Triode', 'Spectre Simulation');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([2/input_freq 4/input_freq]);
title('Input & Output Waveform Comparison');
hold off;

% comparison
figure();
hold on;
plot(out1.tout, out1.sig_in);
plot(out3.tout, out3.sig_out);
plot(tout, waveform_out);
legend('Input', 'With Triode', 'Spectre Simulation');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([2/input_freq 4/input_freq]);
title('Output Waveform Comparison');
hold off;

% close simulink model
close_system(mymodel, 0);