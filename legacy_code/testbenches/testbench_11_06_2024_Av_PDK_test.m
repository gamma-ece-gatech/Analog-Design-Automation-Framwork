%% 11/07/2024
% Testing the Av cell again with FreePDK.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\freePDKswitch\Av";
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
Av1 = AvClass("Av1", 20, 1e6, 3e-12, 10e-12, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Av1}, Av1, 1, Av1, 1);
% close_system(mymodel, 0); return; 

%% time & freq domain plots
% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');

%% netlist automation
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av1.PDK);
netlist_sine1 = netlist_soft_cell_gen(sine1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Av1, 1, Av1.dst_blocks{1}.net, 1, dump);

[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(Av1.src_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_gain_mag_phase(Av1.src_blocks{1}.net, "Av1_vs", netlist_top, dump);
[ocn3, net3, data3_mag, data3_phase] = ocn_plot_gain_mag_phase("Av1_vs", Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", Av1, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_oppoint("gm_buffer", Av1, netlist_top, dump);
[ocn6, net6, data6] = ocn_extract_caps(Av1, netlist_top, dump);

% produce shellscript
netlist_cell = {net1; net2; net3; net4; net5; net6};
ocn_cell = {ocn1; ocn2; ocn3; ocn4; ocn5; ocn6};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% generate optimization code
[bias_tcsh, spectre_tcsh, ocn_tcsh] = optimize_bias_pattern_search(0.9, 0.9, 0.5, 0.1, Av1, Av1.src_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_Av1, netlist_top, dump);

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

figure()
title("Netlist vs. Model (Original)")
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

%% plotting comparison - after back-annotation
[sim_mag_BA, sim_phase_BA, ~] = bode(H2, w);
sim_mag_BA = 20.*log10(sim_mag_BA);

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

%% comparing model with & without back-annotation
figure()
title("With vs. Without Back-annotation")
hold on
yyaxis left
plot(slog, squeeze(sim_mag));
plot(slog, squeeze(sim_mag_BA));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(sim_phase));
plot(slog, squeeze(sim_phase_BA));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Original Gain', 'Back-annotated Gain', 'Original Phase', 'Back-annotated Phase');
hold off

% close simulink model
close_system(mymodel, 0);