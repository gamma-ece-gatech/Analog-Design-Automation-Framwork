%% 12.06.2024
% Testing the Av cell again with the DC model.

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
source1 = PulseSource("source1", input_freq, amplitude, 0.5, 1e-9, 0.9, "voltage", mymodel);
% source1 = SineSource("source1", input_freq, amplitude, 0.9, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(0.9); % set VOCM

% create soft cells
Av1 = AvClass("Av1", 10, 10e6, 5e-12, 20e-12, mymodel);

% finish routing simulink testbench
series_route(source1, 1, sig_in, 1, mymodel);
series_route(source1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Av1}, Av1, 1, Av1, 1);
% close_system(mymodel, 0); return; 

%% time & freq domain plots
% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );
% out1 = sim(mymodel, 'StopTime', num2str(t_stop));

%% netlist automation
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av1.PDK);
netlist_source = netlist_soft_cell_gen(source1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Av1, 1, Av1.dst_blocks{1}.net, 1, dump);

[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(Av1.src_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_gain_mag_phase(Av1.src_blocks{1}.net, "Av1_vs", netlist_top, dump);
[ocn3, net3, data3_mag, data3_phase] = ocn_plot_gain_mag_phase("Av1_vs", Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", Av1, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_oppoint("gm_buffer", Av1, netlist_top, dump);
[ocn6, net6, data6] = ocn_extract_caps(Av1, netlist_top, dump);
[ocn7, net7, data7] = ocn_plot_net_tran_response(tstep, t_stop, source1.dst_blocks{1}.net, netlist_top, dump);
[ocn8, net8, data8] = ocn_plot_net_tran_response(tstep, t_stop, Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn9, net9, data9] = ocn_extract_gain_vid_curve(Av1.src_blocks{1}.net, Av1.dst_blocks{1}.net, source1, 0, 0.01, 1.8, netlist_top, dump);
[ocn10, net10, data10] = ocn_plot_node_tran_response(tstep, t_stop, "inst_Av1.M0:d", netlist_top, dump);
[ocn11, net11, data11] = ocn_plot_node_tran_response(tstep, t_stop, "inst_Av1.M1:d", netlist_top, dump);

% produce shellscript
netlist_cell = {net1; net2; net3; net4; net5; net6; net7; net8; net9; net10; net11};
ocn_cell = {ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn9; ocn10; ocn11};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% generate optimization code
% [bias_tcsh, spectre_tcsh, ocn_tcsh] = optimize_bias_pattern_search(0.9, 0.9, 0.5, 0.1, Av1, Av1.src_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_Av1, netlist_top, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% close_system(mymodel, 0); return; 

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);

[sim_mag, sim_phase, ~] = bode(H, w);
sim_mag = 20.*log10(sim_mag);

%% post-simulation extraction
gm_OTA = post_extract_oppoint(fullfile(dump, data4));
gm_buffer = post_extract_oppoint(fullfile(dump, data5));

gain_OTA = post_extract_DC_gain(fullfile(dump, data2_mag));
gain_buffer = post_extract_DC_gain(fullfile(dump, data3_mag));

Rs = gain_OTA/gm_OTA;
Rout = gain_buffer/gm_buffer;

[Cin_Av1, Cout_Av1, Cs_Av1] = post_extract_caps(fullfile(dump, data6));

%% back-annotation
Av1.backannotate_gm_OTA(gm_OTA);
Av1.backannotate_Rout(Rout);
% Av1.backannotate_gm_buffer(gm_buffer);
Av1.backannotate_Rs(Rs);
Av1.backannotate_inherent_Cin(Cin_Av1);
Av1.backannotate_inherent_Cout(Cout_Av1);
Av1.backannotate_Cs(Cs_Av1);

% re-evaluate bode function
H2 = connect_route({Av1}, Av1, 1, Av1, 1);

%% run Simulink time-domain simulation & retrieve results
% out2 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );
out2 = sim(mymodel, 'StopTime', num2str(t_stop));

% plotting comparison - after back-annotation
[sim_mag_BA, sim_phase_BA, ~] = bode(H2, w);
sim_mag_BA = 20.*log10(sim_mag_BA);

% plot the comparison
figure()
title("Netlist vs. Model (Back-annotated)")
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
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% update triode gain with back-annotation
p = post_extract_gain_vid_curve(4, fullfile(dump, data9));
Av1.backannotate_triode_gain(p);
out3 = sim(mymodel, 'StopTime', num2str(t_stop));

%% update DC model with slewing and clipping
% Av1.add_slewing;
% out4 = sim(mymodel, 'StopTime', num2str(t_stop));

%% compare time-domain responses before & after back-annotation
% get time-domain waveform from simulation
[waveform_in, tin] = post_plot_tran_response(fullfile(dump, data7));
[waveform_out, tout] = post_plot_tran_response(fullfile(dump, data8));
[iinp, tinp] = post_plot_tran_response(fullfile(dump, data10));
[iinm, tinm] = post_plot_tran_response(fullfile(dump, data11));

% plot spectre simulations
figure()
title("Spectre Simulation Results")
hold on
yyaxis left
plot(tin, waveform_in, "LineStyle", "-", "Color", "#0072BD");
plot(tout, waveform_out, "LineStyle", "-", "Color", "#4DBEEE");
ylabel("Voltage (V)");
yyaxis right
plot(tinp, iinp, "LineStyle", "-", "Color", "#D95319");
plot(tinm, iinm, "LineStyle", "-", "Color", "#EDB120");
ylabel("Current (A)");
xlabel("Time (s)");
legend('V_{in}', 'V_{out}', 'I_{in,p}', 'I_{in,m}');
xlim([3/input_freq 4/input_freq]);
hold off

% comparison
figure();
hold on;
% plot(out1.tout, out1.sig_in);
plot(out2.tout, out2.sig_out);
plot(out3.tout, out3.sig_out);
% plot(out4.tout, out4.sig_out);
plot(tout, waveform_out);
legend('No Triode', 'With Triode', 'Spectre Simulation');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([3/input_freq 4/input_freq]);
title('Model vs. Spectre Comparison');
hold off;

% comparison
figure();
hold on;
plot(tin, waveform_in);
plot(out1.tout, out1.sig_in);
plot(out3.tout, out3.sig_out);
plot(tout, waveform_out);
legend('Spectre Input', 'Simulink Pulse', 'DC Model', 'Spectre Output');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([3/input_freq 4/input_freq]);
title('Input and Output Comparison');
hold off;

% close simulink model
close_system(mymodel, 0);
