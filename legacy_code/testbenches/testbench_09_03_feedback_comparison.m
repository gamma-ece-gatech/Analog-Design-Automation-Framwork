%% 08.28.2024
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
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(2.5); % set VOCM

% create soft cells
Gm1 = GmClass("Gm1", 0.0013, 20, -1, 0, mymodel);
Gm1.set_VICM(2.5);
integ1 = integClass("integ1", 1/(3e-12), 20, 3e7, 10e-12, mymodel);

% route input & output ports
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Gm1, 1, integ1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% route feedback
loop_cells = {Gm1, integ1};
voltsum = feedback_route_voltage("voltsum", "-", 1, 1, sine1, 1, integ1, 1, Gm1, 1, integ1, 1, loop_cells, mymodel);

% complete tf routing
% [H, L] = connect_route_with_openloop({Gm1, integ1, voltsum}, voltsum, 1, integ1, 1);

%% plotting responses
% view frequency-domain response using bode plots
% figure()
% l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');

%% netlist automation
dump = dump + "\closed_loop";

% create netlist
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_voltsum = netlist_soft_cell_gen(voltsum, netlist_top, dump);
netlist_series_route(netlist_top, "Gm1", "integ1");
netlist_sumblk_route(netlist_top, "voltsum", "input", "output", "Gm1");
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1.chart, -1, dump);

% for now to bias the input of Gm1, add the following lines to netlist_top:
fid = fopen(netlist_top, 'a+');
fprintf(fid, '\n// temp DC bias to Gm1 input\n');
fprintf(fid, 'Rbias_p (voltsum_voutp VCM) resistor r=1T c=0\n');
fprintf(fid, 'Rbias_m (voltsum_voutm VCM) resistor r=1T c=0\n');
fclose('all');

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase("vin", "vout", netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase("voltsum", netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", "Gm1", netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", "integ1", netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase("voltsum_vout", "Gm1_integ1", netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("Gm1_integ1", "vout", netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_BW_fnd_GBW("vin", "vout", netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_loop_BW_fnd_GBW("voltsum", netlist_top, dump);
[ocn10, net10, data10] = ocn_extract_caps(Gm1, netlist_top, dump);
[ocn11, net11, data11] = ocn_extract_caps(integ1, netlist_top, dump);
nets = {net1, net2, net3, net4, net5, net6, net7, net8, net10, net11};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8, ocn10, ocn11};

% produce shellscript
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

%% back-annotation
gm_Gm1 = post_extract_oppoint(fullfile(dump, data3));
gm_integ1 = post_extract_oppoint(fullfile(dump, data4));

gain_Gm1 = post_extract_DC_gain(fullfile(dump, data5_mag));
gain_integ1 = post_extract_DC_gain(fullfile(dump, data6_mag));

Rout_Gm1 = gain_Gm1/gm_Gm1;
Rout_integ1 = gain_integ1/gm_integ1;

[Cin_Gm1, Cout_Gm1, ~] = post_extract_caps(fullfile(dump, data10));
[Cin_integ1, Cout_integ1, ~] = post_extract_caps(fullfile(dump, data11));

% call back-annotation functions
Gm1.backannotate_Gm(gm_Gm1);
integ1.backannotate_Gm(gm_integ1);
Gm1.backannotate_Rout(Rout_Gm1);
integ1.backannotate_Rout(Rout_integ1);
Gm1.backannotate_inherent_Cin(Cin_Gm1);
Gm1.backannotate_inherent_Cout(Cout_Gm1);
integ1.backannotate_inherent_Cin(gain_integ1*Cin_integ1);
integ1.backannotate_inherent_Cout(Cout_integ1);

% reroute system
[H, L] = connect_route_with_openloop({Gm1, integ1, voltsum}, voltsum, 1, integ1, 1);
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
openloop_BW_model = integ1.BW;
openloop_fnd_model = integ1.fnd;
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
plot(loop_slog, squeeze(sim_phase_loop) - 360);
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
% close_system(mymodel, 0);