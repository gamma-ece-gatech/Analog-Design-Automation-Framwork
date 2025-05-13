%% 12.14.2024
% Testing the gm-integ testbench with the DC model.

clear; clc; 

cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\timedomain\triode_backannotation";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 10e3; % transient input frequency in Hz
amplitude = 0.1;
N = 10000; % number of samples
t_start = 0;
t_stop = 10/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

%% Av system
% assign sources and sinks
% source1 = PulseSource("source1", input_freq, amplitude, 0.5, 1e-9, 0.9, "voltage", mymodel);
source1 = SineSource("source1", input_freq, amplitude, 0.9, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_mid = CVProbeSink('sig_mid', 'current', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(0.9); % set VOCM

Gm1 = GmClass("Gm1", 1.88e-4, 20, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 10, 3e7, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(source1, 1, sig_in, 1, mymodel);
series_route(source1, 1, Gm1, 1, mymodel);
series_route(Gm1, 1, sig_mid, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);
% close_system(mymodel, 0); return; 

%% time & freq domain plots
% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% out1 = sim(mymodel, 'StopTime', num2str(t_stop));

%% netlist automation
netlist_top = netlist_top_level_gen(1.8, 0, dump, Gm1.PDK);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_source1 = netlist_soft_cell_gen(source1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1, 1, integ1.dst_blocks{1}.net, -1, dump);

[ocn0, net0, data0_mag, data0_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, integ1.dst_blocks{1}.net, netlist_top, dump);
[ocn1, net1, data1] = ocn_extract_caps(Gm1, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_caps(integ1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Gm1, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", integ1, netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, Gm1.dst_blocks{1}.net, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase(integ1.src_blocks{1}.net, integ1.dst_blocks{1}.net, netlist_top, dump);
[ocn7, net7, data7] = ocn_plot_net_tran_response(tstep, t_stop, source1.dst_blocks{1}.net, netlist_top, dump);
[ocn8, net8, data8] = ocn_plot_net_tran_response(tstep, t_stop, Gm1.dst_blocks{1}.net, netlist_top, dump);
[ocn9, net9, data9] = ocn_extract_gain_vid_curve(Gm1, Gm1.src_blocks{1}.net, Gm1.dst_blocks{1}.net, source1, 0, 0.01, 1.8, netlist_top, dump);
[ocn10, net10, data10] = ocn_plot_node_tran_response(tstep, t_stop, "inst_Gm1.M0:d", netlist_top, dump);
[ocn11, net11, data11] = ocn_plot_node_tran_response(tstep, t_stop, "inst_Gm1.M1:d", netlist_top, dump);
[ocn12, net12, data12] = ocn_plot_node_tran_response(tstep, t_stop, "inst_integ1.M0:d", netlist_top, dump);
[ocn13, net13, data13] = ocn_plot_node_tran_response(tstep, t_stop, "inst_integ1.M1:d", netlist_top, dump);
[ocn14, net14, data14] = ocn_plot_net_tran_response(tstep, t_stop, integ1.dst_blocks{1}.net, netlist_top, dump);
[ocn15, net15, data15] = ocn_extract_gain_vid_curve(integ1, integ1.src_blocks{1}.net, integ1.dst_blocks{1}.net, 0, 0, 0.01, 1.8, netlist_top, dump);

% produce shellscript
netlist_cell = {net0; net1; net2; net3; net4; net5; net6; net7; net8; net9; net10; net11; net12; net13; net14; net15};
ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn9; ocn10; ocn11; ocn12; ocn13; ocn14; ocn15};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% close_system(mymodel, 0); return; 

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data0_mag), fullfile(dump, data0_phase));

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);

[sim_mag, sim_phase, ~] = bode(H, w);
sim_mag = 20.*log10(sim_mag);

%% post-simulation extraction
[Cin_Gm1, Cout_Gm1, ~] = post_extract_caps(fullfile(dump, data1));
[Cin_integ1, Cout_integ1, ~] = post_extract_caps(fullfile(dump, data2));

gm_Gm1 = post_extract_oppoint(fullfile(dump, data3));
gm_integ1 = post_extract_oppoint(fullfile(dump, data4));

gain_Gm1 = post_extract_DC_gain(fullfile(dump, data5_mag));
gain_integ1 = post_extract_DC_gain(fullfile(dump, data6_mag));

Rout_Gm1 = gain_Gm1/gm_Gm1;
Rout_integ1 = gain_integ1/gm_integ1;

%% back-annotation
Gm1.backannotate_Gm(gm_Gm1);
integ1.backannotate_Gm(gm_integ1);
Gm1.backannotate_Rout(Rout_Gm1);
integ1.backannotate_Rout(Rout_integ1);
Gm1.backannotate_inherent_Cin(Cin_Gm1);
integ1.backannotate_inherent_Cin(integ1.Av*Cin_integ1);
Gm1.backannotate_inherent_Cout(Cout_Gm1);
integ1.backannotate_inherent_Cout(Cout_integ1);

% re-evaluate bode function
H2 = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

%% run Simulink time-domain simulation & retrieve results
out2 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );
% out2 = sim(mymodel, 'StopTime', num2str(t_stop));

% % plotting comparison - after back-annotation
% [sim_mag_BA, sim_phase_BA, ~] = bode(H2, w);
% sim_mag_BA = 20.*log10(sim_mag_BA);
% 
% % plot the comparison
% figure()
% title("Netlist vs. Model (Back-annotated)")
% hold on
% yyaxis left
% plot(slog, gain_mag);
% plot(slog, squeeze(sim_mag_BA));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog, gain_phase);
% plot(slog, squeeze(sim_phase_BA));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
% hold off

%% update triode gain with back-annotation
p1 = post_extract_gain_vid_curve(7, fullfile(dump, data9));
p2 = post_extract_gain_vid_curve(7, fullfile(dump, data15));
Gm1.backannotate_triode_gain(p1);
integ1.backannotate_triode_gain(p2);
out3 = sim(mymodel, 'StopTime', num2str(t_stop), 'MaxStep', num2str(1/input_freq/50));

%% update DC model with slewing and clipping
% Gm1.add_slewing;
% integ1.add_slewing;
% out4 = sim(mymodel, 'StopTime', num2str(t_stop));

%% compare time-domain responses before & after back-annotation
% get time-domain waveform from simulation
[waveform_in, tin] = post_plot_tran_response(fullfile(dump, data7));
[waveform_out1, tout1] = post_plot_tran_response(fullfile(dump, data8));
[waveform_out2, tout2] = post_plot_tran_response(fullfile(dump, data14));
[gm_iinp, gm_tinp] = post_plot_tran_response(fullfile(dump, data10));
[gm_iinm, gm_tinm] = post_plot_tran_response(fullfile(dump, data11));
[integ_iinp, integ_tinp] = post_plot_tran_response(fullfile(dump, data12));
[integ_iinm, integ_tinm] = post_plot_tran_response(fullfile(dump, data13));

% plot spectre simulations
figure()
title("Spectre Simulation Results - Gm")
hold on
yyaxis left
plot(tin, waveform_in, "LineStyle", "-", "Color", "#0072BD");
plot(tout1, waveform_out1, "LineStyle", "-", "Color", "#4DBEEE");
plot(out3.tout, out3.sig_mid.*Gm1.Rout, "LineStyle", "-", "Color", "#000000");
ylabel("Voltage (V)");
yyaxis right
plot(gm_tinp, gm_iinp, "LineStyle", "-", "Color", "#D95319");
plot(gm_tinm, gm_iinm, "LineStyle", "-", "Color", "#EDB120");
ylabel("Current (A)");
xlabel("Time (s)");
legend('Gm V_{in}', 'Gm V_{out}', 'Model', 'Gm I_{in,p}', 'Gm I_{in,m}');
xlim([3/input_freq 4/input_freq]);
hold off

figure()
title("Spectre Simulation Results - Integ")
hold on
yyaxis left
plot(tout1, waveform_out1, "LineStyle", "-", "Color", "#0072BD");
plot(tout2, waveform_out2, "LineStyle", "-", "Color", "#4DBEEE");
plot(out3.tout, out3.sig_out, "LineStyle", "-", "Color", "#000000");
ylabel("Voltage (V)");
yyaxis right
plot(integ_tinp, integ_iinp, "LineStyle", "-", "Color", "#7E2F8E");
plot(integ_tinm, integ_iinm, "LineStyle", "-", "Color", "#A2142F");
ylabel("Current (A)");
xlabel("Time (s)");
legend('Integ V_{in}', 'Integ V_{out}', 'Model', 'Integ I_{in,p}', 'Integ I_{in,m}');
xlim([3/input_freq 4/input_freq]);
hold off

% plot comparisons
figure()
title('Spectre vs. Model - Gm');
hold on
plot(tin, waveform_in);
plot(tout1, waveform_out1);
plot(out3.tout, out3.sig_mid.*Gm1.Rout);
legend('Input', 'Spectre Output', 'Model Output');
xlabel('Time (s)'); ylabel('Voltage (V)');
xlim([3/input_freq 4/input_freq]);
hold off

% plot comparisons
figure()
title('Spectre vs. Model - Integ');
hold on
plot(tout1, waveform_out1);
plot(tout2, waveform_out2);
plot(out3.tout, out3.sig_out);
legend('Input', 'Spectre Output', 'Model Output');
xlabel('Time (s)'); ylabel('Voltage (V)');
xlim([3/input_freq 4/input_freq]);
hold off

% close simulink model
% close_system(mymodel, 0);
