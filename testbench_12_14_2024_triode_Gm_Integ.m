%% 12.14.2024
% Testing the gm-integ testbench with the DC model.

clear; clc; 
cd 'C:\Users\sandr\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
mymodel = 'temp_workspace';
open_system(new_system(mymodel)); % create new simulink file programmatically
netlist_only = 0;

%% initializing testbench
% specify time-domain input signal
input_freq = 10e6; % transient input frequency in Hz
amplitude = 0.1;
N = 10000; % number of samples
t_start = 0;
t_stop = 10/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

%% soft cell system
% assign sources and sinks
source1 = SineSource("source1", input_freq, amplitude, 0.9, "voltage", 1, mymodel);
sig_in = IVSink('sig_in', 'voltage', Inf, 0, 1, mymodel);
sig_mid = IVSink('sig_mid', 'current', Inf, 0, 1, mymodel);
sig_out = IVSink('sig_out', 'voltage', Inf, 10e-12, 1, mymodel);
sig_out.set_VICM(0.9); % set VOCM

% Gm/2/pi/Cc = 10^7
Gm1 = GmClass("Gm1", 1.88e-4, 20, 0, 0, mymodel);
integ1 = integIVClass("integ1", 1/(3e-12), 10, 3e7, 10e-12, 1, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(source1, 1, sig_in, 1, mymodel);
series_route(source1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);
series_route(Gm1, 1, sig_mid, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

%% time & freq domain plots
% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
% out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% out = out1.sig_out; in = out1.sig_in;
% 
% figure()
% title("Simulink Transient Response")
% hold on
% plot(out1.tout, in);
% plot(out1.tout, out);
% ylabel("Signal (V)");
% xlabel("Time (s)");
% legend('Vin', 'Vout');
% hold off

%% netlist automation
netlist_top = netlist_top_level_gen(1.8, 0, dump, Gm1.PDK);
netlist_1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_2 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_source1 = netlist_soft_cell_gen(source1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_3 = netlist_cmfb_gen(netlist_top, Gm1, integ1.dst_blocks{1}.net, -1, dump);
subckts = {netlist_1; netlist_2; netlist_3};

[ocn0, net0, data0_mag, data0_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, integ1.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn1, net1, data1] = ocn_extract_caps(Gm1, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_caps(integ1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", "M0", Gm1, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", "M0", integ1, netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, Gm1.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase(integ1.src_blocks{1}.net, integ1.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_gain_vid_curve(Gm1, Gm1.src_blocks{1}.net, Gm1.dst_blocks{1}.net, source1, 0, 0.01, 1.8, 1, netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_gain_vid_curve(integ1, integ1.src_blocks{1}.net, integ1.dst_blocks{1}.net, 0, 0, 0.01, 1.8, 1, netlist_top, dump);
[ocn9, net9, data9] = ocn_plot_net_tran_response(tstep, t_stop, source1.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn10, net10, data10] = ocn_plot_net_tran_response(tstep, t_stop, Gm1.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn11, net11, data11] = ocn_plot_net_tran_response(tstep, t_stop, integ1.dst_blocks{1}.net, 1, netlist_top, dump);

% produce shellscript
netlist_cell = {net0; net1; net2; net3; net4; net5; net6; net7; net8; net9; net10; net11};
ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn9; ocn10; ocn11};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% close_system(mymodel, 0); return; 
if netlist_only
    files_cell = [subckts; unique(string(netlist_cell)); unique(string(ocn_cell)); {myshellscript}];
    ssh_upload(files_cell, "gamma2", "~/analog_automation/netlist");        
    close_system(mymodel, 0); return; 
end

try
    % download files from server (requires password-less SSH)
    system("scp gamma2:~/analog_automation/netlist/*.txt " + dump);
catch
    fprintf("Downloading files from SSH failed!\n")
end


%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data0_mag), fullfile(dump, data0_phase), 0);

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);

[sim_mag, sim_phase, ~] = bode(H, w);
sim_mag = 20.*log10(sim_mag);

% plot the comparison
figure()
title("Netlist vs. Model")
hold on
yyaxis left
plot(slog, gain_mag);
plot(slog, squeeze(sim_mag));
xlim([slog(1), slog(end)]);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(sim_phase));
xlim([slog(1), slog(end)]);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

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
xlim([slog(1), slog(end)]);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(sim_phase_BA));
xlim([slog(1), slog(end)]);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

% close simulink model
close_system(mymodel, 0); return

%% update triode gain with back-annotation
p1 = post_extract_gain_vid_curve(7, fullfile(dump, data7), 0);
p2 = post_extract_gain_vid_curve(7, fullfile(dump, data8), 0);
Gm1.backannotate_triode_gain(p1);
integ1.backannotate_triode_gain(p2);
out3 = sim(mymodel, 'StopTime', num2str(t_stop), 'MaxStep', num2str(1/input_freq/50));

%% update DC model with slewing and clipping
% Gm1.add_slewing;
% integ1.add_slewing;
% out4 = sim(mymodel, 'StopTime', num2str(t_stop));

%% compare time-domain responses before & after back-annotation
% get time-domain waveform from simulation
[waveform_in, tin] = post_plot_tran_response(fullfile(dump, data9), 0);
[waveform_out1, tout1] = post_plot_tran_response(fullfile(dump, data10), 0);
[waveform_out2, tout2] = post_plot_tran_response(fullfile(dump, data11), 0);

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
close_system(mymodel, 0);
