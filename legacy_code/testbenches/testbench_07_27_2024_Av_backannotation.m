%% 07.27.2024
% Testing netlist automation.
% For Av cell.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\Av_2_stage_v3";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% Av system

% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

% assign sources and sinks
sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(2.5); % set VOCM

% create soft cells
Av1 = AvClass("Av1", 30, 1e7, 10e-12, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Av1}, Av1, 1, Av1, 1);

%% time & freq domain plots
% view frequency-domain response using bode plots
figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');

%% netlist automation
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Av1.chart, 1, dump);
% open(netlist_top);
% open(netlist_cmfb);
% open(netlist_Av1);

% [ocn1, net1, data1] = ocn_extract_Rout("voutp", netlist_top, dump);
% [ocn2, net2, data2] = ocn_extract_Rout("vsp", netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("vin", "vs", netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("vs", "vout", netlist_top, dump);
[ocn7, net7, data7_mag, data7_phase] = ocn_plot_gain_mag_phase("vin", "vout", netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", "Av1", netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm_buffer", "Av1", netlist_top, dump);

% produce shellscript
netlist_cell = {net3; net4; net5; net6; net7};
ocn_cell = {ocn3; ocn4; ocn5; ocn6; ocn7};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);
open(myshellscript);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% return % run on server

%% post-simulation extraction
% [Rs_old, Cs] = post_extract_Rout(fullfile(dump, data2));
% [Rout_old, Cout] = post_extract_Rout(fullfile(dump, data1));
gm_OTA = post_extract_oppoint(fullfile(dump, data3));
gm_buffer = post_extract_oppoint(fullfile(dump, data4));

gain_OTA = post_extract_DC_gain(fullfile(dump, data5_mag));
gain_buffer = post_extract_DC_gain(fullfile(dump, data6_mag));

Rs = gain_OTA/gm_OTA;
Rout = gain_buffer/gm_buffer;

[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data7_mag), fullfile(dump, data7_phase));

%% bode comparison
w = 2.*pi.*s;
[sim_mag, sim_phase, sim_w] = bode(H, w);
s_log = log10(s);
sim_mag = 20.*log10(sim_mag);

figure()
title("Netlist vs. Soft Cell Model Bode Comparison")
hold on
yyaxis left
plot(s_log, gain_mag);
plot(s_log, squeeze(sim_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(s_log, gain_phase);
plot(s_log, squeeze(sim_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend("Netlist", "Model", "Netlist", "Model");
hold off

%% back-annotation
Av1.backannotate_gm_OTA(gm_OTA);
Av1.backannotate_Rout(Rout);
Av1.backannotate_gm_buffer(gm_buffer);
Av1.backannotate_Rs(Rs);

% re-evaluate bode function
H2 = connect_route({Av1}, Av1, 1, Av1, 1);

%% time & freq domain plots
% view frequency-domain response using bode plots
figure()
h2 = bodeplot(H2, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h2,'FreqUnits','Hz');

% run Simulink time-domain simulation & retrieve results
% out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't'); 

% plot time-domain response
% figure();
% hold on;
% plot(out.tout, out.sig_in);
% plot(out.tout, out.sig_out);
% legend('Input', 'Output');
% xlabel('Time (s)'); 
% ylabel('Signal Amplitude');
% title('Time Domain Response');
% xlim([t_start t_stop]);
% hold off;

%% bode comparison (post-backannotation)
[sim_mag_2, sim_phase_2, sim_w_2] = bode(H2, w);
sim_mag_2 = 20.*log10(sim_mag_2);

figure()
title("Netlist vs. Back-annotated Model Bode Comparison")
hold on
yyaxis left
plot(s_log, gain_mag);
plot(s_log, squeeze(sim_mag_2));
ylabel("Magnitude (dB)");
yyaxis right
plot(s_log, gain_phase);
plot(s_log, squeeze(sim_phase_2));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend("Netlist", "Model", "Netlist", "Model");
hold off

%% bode comparison (pre vs post back-annotation)
figure()
title("Before vs. After Back-annotation Comparison")
hold on
yyaxis left
plot(s_log, squeeze(sim_mag));
plot(s_log, squeeze(sim_mag_2));
ylabel("Magnitude (dB)");
yyaxis right
plot(s_log, squeeze(sim_phase));
plot(s_log, squeeze(sim_phase_2));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend("Original", "Back-annotated", "Original", "Back-annotated");
hold off
