%% 08.03.2024
% Testing capacitance back-annotation code.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\caps";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% Gm-C system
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

%% av testbench
% create soft cells
Av1 = AvClass("Av1", 800, 8e6, 10e-12, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% compete tf routing
H = connect_route({Av1}, Av1, 1, Av1, 1);

% view frequency-domain response using bode plots
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');


%% netlist automation
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Av1.chart, 1, dump);

[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase("vin", "vs", netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_gain_mag_phase("vs", "vout", netlist_top, dump);
[ocn3, net3, data3_mag, data3_phase] = ocn_plot_gain_mag_phase("vin", "vout", netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_caps("Av1", Av1.chart.topology, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_oppoint("gm", "Av1", netlist_top, dump);
[ocn6, net6, data6] = ocn_extract_oppoint("gm_buffer", "Av1", netlist_top, dump);

% produce shellscript
netlist_cell = {net1, net2, net3, net4, net5, net6};
ocn_cell = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% return

%% post-simulation extraction
[Cin_Av1, Cout_Av1, Cs_Av1] = post_extract_caps(fullfile(dump, data4));

gm = post_extract_oppoint(fullfile(dump, data5));
gm_buffer = post_extract_oppoint(fullfile(dump, data6));

gain_1 = post_extract_DC_gain(fullfile(dump, data1_mag));
gain_2 = post_extract_DC_gain(fullfile(dump, data2_mag));

% [gain1_mag, gain1_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data3_mag), fullfile(dump, data3_phase));
% [gain2_mag, gain2_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data4_mag), fullfile(dump, data4_phase));
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data3_mag), fullfile(dump, data3_phase));
w = 2.*pi.*s;

% get model bode function
[sim_mag, sim_phase, sim_w] = bode(H, w);
s_log = log10(s);
sim_mag = 20.*log10(sim_mag);

%% bode comparison
figure()
title("Netlist vs. No Back-Annotation Bode Comparison")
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

%% back-annotation : gm / Rout
Av1.backannotate_gm_OTA(gm);
Av1.backannotate_gm_buffer(gm_buffer);
Av1.backannotate_Rs(gain_1/gm);
Av1.backannotate_Rout(gain_2/gm_buffer);

% re-evaluate bode function
H1 = connect_route({Av1}, Av1, 1, Av1, 1);
[sim_mag_1, sim_phase_1, sim_w_1] = bode(H1, w);
sim_mag_1 = 20.*log10(sim_mag_1);

%% bode comparison
figure()
title("Netlist vs. First Back-Annotation Bode Comparison")
hold on
yyaxis left
plot(s_log, gain_mag);
plot(s_log, squeeze(sim_mag_1));
ylabel("Magnitude (dB)");
yyaxis right
plot(s_log, gain_phase);
plot(s_log, squeeze(sim_phase_1));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend("Netlist", "Model", "Netlist", "Model");
hold off

%% back-annotation : caps
old_Cout = Av1.Cout; old_Cin = Av1.Cin; old_Cs = Av1.chart.Cs;
old_fs = Av1.fs; old_fout = Av1.fout;

Av1.backannotate_inherent_Cin(Cin_Av1);
Av1.backannotate_inherent_Cout(Cout_Av1);
Av1.backannotate_Cs(Cs_Av1);

% captab?
% integ1.modify_Cin(3.44e-12)
% integ1.modify_Cout(1.01e-11);

% re-evaluate bode function
H2 = connect_route({Av1}, Av1, 1, Av1, 1);
[sim_mag_2, sim_phase_2, sim_w_2] = bode(H2, w);
sim_mag_2 = 20.*log10(sim_mag_2);

%% bode comparison
figure()
title("Netlist vs. Second Back-Annotation Bode Comparison")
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

%% bode comparison (pre vs post caps back-annotation)
figure()
title("Before vs. After C Back-annotation Comparison")
hold on
yyaxis left
plot(s_log, squeeze(sim_mag_1));
plot(s_log, squeeze(sim_mag_2));
ylabel("Magnitude (dB)");
yyaxis right
plot(s_log, squeeze(sim_phase_1));
plot(s_log, squeeze(sim_phase_2));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend("Original", "C-Annotated", "Original", "C-annotated");
hold off

clc;

%% print Cin/Cout change
fprintf("new_cin/old_cin: %0.4f\n", Av1.Cin/old_Cin);
fprintf("new_cs/old_cs: %0.4f\n", Cs_Av1/old_Cs);
fprintf("new_cout/old_cout: %0.4f\n", Av1.Cout/old_Cout);
fprintf("new_fs/old_fs: %0.4f\n", Av1.fs/old_fs);
fprintf("new_fout/old_fout: %0.4f\n", Av1.fout/old_fout);


