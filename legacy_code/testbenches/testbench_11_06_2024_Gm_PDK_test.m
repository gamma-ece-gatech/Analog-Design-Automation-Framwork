%% 11/06/2024
% Testing the Gm-integ cell again with FreePDK.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\freePDKswitch\Gm_integ_telescopic";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% Gm-C system
% specify time-domain input signal
input_freq = 10e3; % transient input frequency in Hz
N = 10000; % number of samples
t_start = 0;
t_stop = 20/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

% assign sources and sinks
sine1 = SineSource("sine1", input_freq, 1e-4, 0.9, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(0.9); % set VOCM

% create soft cells
Gm1 = GmClass("Gm1", 1.88e-4, 100, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 100, 3e7, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');
% close_system(mymodel, 0); return; 

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );

%% netlist automation
netlist_top = netlist_top_level_gen(1.8, 0, dump, Gm1.PDK);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_sine1 = netlist_soft_cell_gen(sine1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1, 1, integ1.dst_blocks{1}.net, -1, dump);
% open(netlist_top);

[ocn1, net1, data1] = ocn_extract_caps(Gm1, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_caps(integ1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Gm1, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", integ1, netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, Gm1.dst_blocks{1}.net, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase(integ1.src_blocks{1}.net, integ1.dst_blocks{1}.net, netlist_top, dump);
[ocn7, net7, data7_mag, data7_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, integ1.dst_blocks{1}.net, netlist_top, dump);
[net8, data8] = extract_DC_node_voltages(netlist_top, dump);

% produce shellscript
netlist_cell = {net1; net2; net3; net4; net5; net6; net7; net8};
ocn_cell = {ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% generate optimization code
[bias_tcsh1, spectre_tcsh1, ocn_tcsh1] = optimize_bias_pattern_search(0.9, 0.9, 0.5, 0.1, Gm1, Gm1.src_blocks{1}.net, integ1.dst_blocks{1}.net, netlist_Gm1, netlist_top, dump);
[bias_tcsh2, spectre_tcsh2, ocn_tcsh2] = optimize_bias_pattern_search(0.9, 0.9, 0.5, 0.1, integ1, Gm1.src_blocks{1}.net, integ1.dst_blocks{1}.net, netlist_integ1, netlist_top, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
% close_system(mymodel, 0); return; 

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data7_mag), fullfile(dump, data7_phase));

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

%% compare time-domain responses before & after back-annotation
% plot time-domain response
figure();
hold on;
plot(out1.tout, out1.sig_in);
plot(out1.tout, out1.sig_out);
plot(out2.tout, out2.sig_out);
legend('Input', 'Output (Original)', 'Output (Back-annotated)');
xlabel('Time (s)'); ylabel('Signal Amplitude');
xlim([t_start t_stop]);
hold off;

%% get FFTs of time domain response

% calculate fft
% win = blackmanharris(N);
fft_in = fft(out1.sig_in, N);
fft_out1 = fft(out1.sig_out, N);
fft_out2 = fft(out2.sig_out, N);

% calculate frequency axis
f = Fs.*(0:1:(N - 1))./N;
logf = log10(f);

figure();
hold on;
plot(logf, 20.*log10(abs(fft_in)));
plot(logf, 20.*log10(abs(fft_out1)));
plot(logf, 20.*log10(abs(fft_out2)));
legend('Input FFT', 'Original Output FFT', 'Back-Annotated Output FFT');
xlim([logf(2), log10(f(end)/2)]);
title('FFT of Simulink Results');
xlabel('Frequency (Hz)');
ylabel('Magnitude (dB20)');
hold off;

% close simulink model
close_system(mymodel, 0);