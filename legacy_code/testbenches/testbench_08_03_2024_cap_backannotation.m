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

%% gm-integ testbench
% create soft cells
Gm1 = GmClass("Gm1", 0.0013, 250, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 20, 6e7, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

% view frequency-domain response using bode plots
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');

%% netlist automation
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_series_route(netlist_top, "Gm1", "integ1", dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1.chart, -1, dump);

[ocn3, net3, data3_mag, data3_phase] = ocn_plot_gain_mag_phase("vin", "Gm1_integ1", netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase("Gm1_integ1", "vout", netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("vin", "vout", netlist_top, dump);
[ocn1, net1, data1] = ocn_extract_caps("Gm1", Gm1.chart.topology, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_caps("integ1", integ1.chart.topology, netlist_top, dump);
[ocn6, net6, data6] = ocn_extract_oppoint("gm", "Gm1", netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_oppoint("gm", "integ1", netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_captabs(netlist_top, dump);
[ocn9, net9, data9] = ocn_extract_BW_fnd_GBW(netlist_top, dump);

% produce shellscript
netlist_cell = {net1, net2, net3, net4, net5, net6, net7, net8, net9};
ocn_cell = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8, ocn9};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

%% post-simulation extraction
[Cin_Gm1, Cout_Gm1, ~] = post_extract_caps(fullfile(dump, data1));
% Cin_Gm1_old = Gm1.inherent_Cin; Cout_Gm1_old = Gm1.inherent_Cout;

[Cin_integ1, Cout_integ1, ~] = post_extract_caps(fullfile(dump, data2));
% Cin_integ1_old = integ1.inherent_Cin; Cout_integ1_old = integ1.inherent_Cout;

% captabs
cin = post_extract_captabs("Gm1_integ1p", "none", fullfile(dump, data8));
cout = post_extract_captabs("voutp", "none", fullfile(dump, data8));

gm_Gm1 = post_extract_oppoint(fullfile(dump, data6));
gm_integ1 = post_extract_oppoint(fullfile(dump, data7));

gain_Gm1 = post_extract_DC_gain(fullfile(dump, data3_mag));
gain_integ1 = post_extract_DC_gain(fullfile(dump, data4_mag));

[netlist_BW, netlist_fnd, netlist_GBW] = post_extract_BW_fnd_GBW(fullfile(dump, data9));

% [gain1_mag, gain1_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data3_mag), fullfile(dump, data3_phase));
% [gain2_mag, gain2_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data4_mag), fullfile(dump, data4_phase));
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data5_mag), fullfile(dump, data5_phase));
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
Gm1.backannotate_Gm(gm_Gm1);
integ1.backannotate_Gm(gm_integ1);
Gm1.backannotate_Rout(gain_Gm1/gm_Gm1);
integ1.backannotate_Rout(gain_integ1/gm_integ1);

% re-evaluate bode function
H1 = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);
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
old_Cout = integ1.Cout; old_Cin = integ1.Cin;
old_BW = integ1.BW; old_fnd = integ1.fnd;
old_Av1 = Gm1.Gm*Gm1.Rout; old_Av2 = integ1.Av; old_Av = old_Av1*old_Av2;

% Gm1.backannotate_inherent_Cin(Cin_Gm1);
% integ1.backannotate_inherent_Cin(Cin_integ1);
% Gm1.backannotate_inherent_Cout(Cout_Gm1);
% integ1.backannotate_inherent_Cout(Cout_integ1);

% captab
integ1.modify_Cin(cin*integ1.Av);
integ1.modify_Cout(cout);

% re-evaluate bode function
H2 = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);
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
fprintf("new_cin/old_cin: %0.4f\n", integ1.Cin/old_Cin);
fprintf("new_cout/old_cout: %0.4f\n", integ1.Cout/old_Cout);
fprintf("new_BW/old_BW: %0.4f\n", integ1.BW/old_BW);
fprintf("new_fnd/old_fnd: %0.4f\n", integ1.fnd/old_fnd);
