%% 11/19/2024
% Testing the Av cell again with the DC model.

clear; clc; 

cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\timedomain\DC_test";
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
pulse1 = PulseSource("pulse1", input_freq, amplitude, 0.5, 0.9, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(0.9); % set VOCM

% create soft cells
Av1 = AvClass("Av1", 10, 1e6, 3e-12, 10e-12, mymodel);

% finish routing simulink testbench
series_route(pulse1, 1, sig_in, 1, mymodel);
series_route(pulse1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% add DC model
Av1.add_DC_model;

% complete tf routing
H = connect_route({Av1}, Av1, 1, Av1, 1);
% close_system(mymodel, 0); return; 

%% time & freq domain plots
% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
% out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );
out1 = sim(mymodel, 'StopTime', num2str(t_stop));

%% netlist automation
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av1.PDK);
netlist_pulse = netlist_soft_cell_gen(pulse1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Av1, 1, Av1.dst_blocks{1}.net, 1, dump);

[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(Av1.src_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_gain_mag_phase(Av1.src_blocks{1}.net, "Av1_vs", netlist_top, dump);
[ocn3, net3, data3_mag, data3_phase] = ocn_plot_gain_mag_phase("Av1_vs", Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", Av1, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_oppoint("gm_buffer", Av1, netlist_top, dump);
[ocn6, net6, data6] = ocn_extract_caps(Av1, netlist_top, dump);
[ocn7, net7, data7] = ocn_plot_tran_response(tstep, t_stop, pulse1.dst_blocks{1}.net, netlist_top, dump);
[ocn8, net8, data8] = ocn_plot_tran_response(tstep, t_stop, Av1.dst_blocks{1}.net, netlist_top, dump);

% produce shellscript
netlist_cell = {net1; net2; net3; net4; net5; net6; net7; net8};
ocn_cell = {ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8};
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

% figure()
% title("Netlist vs. Model (Original)")
% hold on
% yyaxis left
% plot(slog, gain_mag);
% plot(slog, squeeze(sim_mag));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog, gain_phase);
% plot(slog, squeeze(sim_phase));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
% hold off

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
% figure()
% title("With vs. Without Back-annotation")
% hold on
% yyaxis left
% plot(slog, squeeze(sim_mag));
% plot(slog, squeeze(sim_mag_BA));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog, squeeze(sim_phase));
% plot(slog, squeeze(sim_phase_BA));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Original Gain', 'Back-annotated Gain', 'Original Phase', 'Back-annotated Phase');
% hold off

%% compare time-domain responses before & after back-annotation
% get time-domain waveform from simulation
[waveform_in, tin] = post_plot_tran_response(fullfile(dump, data7));
[waveform_out, tout] = post_plot_tran_response(fullfile(dump, data8));

% plot time-domain response
figure();
hold on;
plot(out1.tout, out1.sig_in);
plot(out1.tout, out1.sig_out);
plot(out2.tout, out2.sig_out);
legend('Input', 'Output (Original)', 'Output (Back-annotated)');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([t_start t_stop]);
title('Model Waveform');
hold off;

% plot time-domain response
figure();
hold on;
plot(tin, waveform_in);
plot(tout, waveform_out);
legend('Input', 'Output');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([t_start t_stop]);
title('Spectre-simulated Waveform');
hold off;

% comparison
figure();
hold on;
plot(out2.tout, out2.sig_in);
plot(out2.tout, out2.sig_out);
plot(tout, waveform_out);
legend('Input', 'Back-annotated Model', 'Spectre Simulation');
xlabel('Time (s)'); ylabel('Signal Amplitude (V)');
xlim([0 1/input_freq]);
title('Output Waveform Comparison');
hold off;

%% get FFTs of time domain response
% NOTE: doesn't work without fixed time step
close_system(mymodel, 0); return

% calculate fft
% win = blackmanharris(N);
% convert to voltage magnitude by scaling by 1/N
fft_in = fft(out1.sig_in, N)./N;
fft_out1 = fft(out1.sig_out, N)./N;
fft_out2 = fft(out2.sig_out, N)./N;

% calculate frequency axis
f = Fs.*(0:1:(N - 1))./N;
logf = log10(f);

figure();
hold on;
plot(logf, 20.*log10(abs(fft_in)));
plot(logf, 20.*log10(abs(fft_out1)));
plot(logf, 20.*log10(abs(fft_out2)));
legend('Input FFT', 'Original Output FFT', 'Back-Annotated Output FFT');
xlim([logf(2), log10(Fs*(N-1)/N/2)]);
title('FFT of Simulink Results');
xlabel('Frequency (Hz)');
ylabel('Magnitude (dB20)');
hold off;

% calculate fft of spectre simulation
Nnet = length(tout);
fft_net_in = fft(waveform_in, Nnet)./Nnet;
fft_net_out = fft(waveform_out, Nnet)./Nnet;

% calculate frequency axis
Fs_net = 1/(tout(2) - tout(1));
fnet = Fs_net.*(0:1:(Nnet - 1))./Nnet;
logfnet = log10(fnet);

figure();
hold on;
plot(logfnet, 20.*log10(abs(fft_net_in)));
plot(logfnet, 20.*log10(abs(fft_net_out)));
legend('Input FFT', 'Output FFT');
xlim([logfnet(2), log10(fnet(end)/2)]);
title('FFT of Spectre Results');
xlabel('Frequency (Hz)');
ylabel('Magnitude (dB20)');
hold off;

% FFT comparison
figure();
hold on;
plot(logf, 20.*log10(abs(fft_out2)));
plot(logfnet, 20.*log10(abs(fft_net_out)));
% plot(logf, 20.*log10(abs(fft_in)));
legend('Model Output', 'Spectre Output');
xlim([logf(2), log10(f(end)/2)]);
title('FFT Comparison');
xlabel('Frequency (Hz)');
ylabel('Magnitude (dB20)');
hold off;

% close simulink model
close_system(mymodel, 0);
