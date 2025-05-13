%% 11.02.2024
% Testing rauch filter generator

clear; clc; 

% set path
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project'

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\freePDKswitch\rauch";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 500e3; % transient input frequency in Hz
N = 10000; % number of samples
t_start = 0;
t_stop = 20/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', input_freq, 1e-3, 0.9, "voltage", mymodel);
sig_in = IVSink('sig_in', 'voltage', 1, 0, mymodel);
sig_out = IVSink('sig_out', 'voltage', 1, 10e-12, mymodel);

% generate rauch filter
tag = "LPF"; plot_switch = 1;
[H_biquad, L_biquad, soft_cell_array] = generate_rauch_filter(50e3, 1, 0.7, 10e6, tag, sine1, 1, sig_out, 1, mymodel);
sum_outer = soft_cell_array{1};
sum_inner = soft_cell_array{2};
Av = soft_cell_array{3};

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Av, 1, sig_out, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, Av.tf.OutputName);
% [H, L] = connect_route_with_openloop({Av, sum_inner}, sum_inner, 1, Av, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');
% figure()
% l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );

%% netlist automation
% dump = dump + "\" + tag;

% create netlist
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av.PDK);
netlist_sine = netlist_soft_cell_gen(sine1, netlist_top, 1, dump);
netlist_load = netlist_soft_cell_gen(sig_out, netlist_top, 1, dump);
netlist_Av = netlist_soft_cell_gen(Av, netlist_top, 1, dump);
netlist_sum1 = netlist_soft_cell_gen(sum_inner, netlist_top, 1, dump);
netlist_sum2 = netlist_soft_cell_gen(sum_outer, netlist_top, 1, dump);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av, 1, Av.dst_blocks{1}.net, 1, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_outer.src_blocks{1}.net, Av.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum_inner, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Av, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase(sum_inner.dst_blocks{1}.net, "Av_vs", 1, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_caps(Av, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("Av_vs", Av.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_oppoint("gm_buffer", Av, netlist_top, dump);
nets = {net1, net2, net3, net4, net5, net6, net7};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7};

% generate optimization code
% [bias_tcsh, spectre_tcsh, ocn_tcsh] = optimize_bias_pattern_search(1, 1, 2, 0.1, Av, netlist_Av, netlist_top, dump);

% produce shellscript
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);
% close_system(mymodel, 0); return; 

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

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

figure()
title("Netlist vs. Model Original (Open-Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(sim_mag_loop));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(sim_phase_loop));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Netlist vs. Model Original (Closed-Loop)")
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

%% back-annotation
% extract parameters from spectre simulation
gm_Av = post_extract_oppoint(fullfile(dump, data3));
gain_Av = post_extract_DC_gain(fullfile(dump, data4_mag));
gm_buffer_Av = post_extract_oppoint(fullfile(dump, data7));
gain_Av_buffer = post_extract_DC_gain(fullfile(dump, data6_mag));
Rs_Av = gain_Av/gm_Av;
Rout_Av = gain_Av_buffer/gm_buffer_Av;
[Cin_Av, Cout_Av, Cs_Av] = post_extract_caps(fullfile(dump, data5));

% call back-annotation functions
Av.backannotate_gm_OTA(-gm_Av);
Av.backannotate_Rs(Rs_Av);
Av.backannotate_inherent_Cin(Cin_Av);
Av.backannotate_Cs(Cs_Av);
Av.backannotate_inherent_Cout(Cout_Av);
% Av.backannotate_gm_buffer(gm_buffer_Av);
% Av.backannotate_Rout(1e3);

% reroute system
% complete tf routing
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, Av.tf.OutputName);
% [H, L] = connect_route_with_openloop({Av, sum_inner}, sum_inner, 1, Av, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');
% figure()
% l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
out2 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );

%% plotting comparison - after back-annotation
[sim_mag_BA, sim_phase_BA, ~] = bode(H, w);
sim_mag_BA = 20.*log10(sim_mag_BA);

[sim_mag_loop_BA, sim_phase_loop_BA, ~] = bode(L, loop_w);
sim_mag_loop_BA = 20.*log10(sim_mag_loop_BA);

figure()
title("Netlist vs. Model Back-annotated (Open-Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(sim_mag_loop_BA));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(sim_phase_loop_BA));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Netlist vs. Model Back-annotated (Closed-Loop)")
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
title("With vs. Without Back-annotation (Closed Loop)")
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

figure()
title("With vs. Without Back-annotation (Open Loop)")
hold on
yyaxis left
plot(loop_slog, squeeze(sim_mag_loop));
plot(loop_slog, squeeze(sim_mag_loop_BA));
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, squeeze(sim_phase_loop));
plot(loop_slog, squeeze(sim_phase_loop_BA));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Original Gain', 'Back-annotated Gain', 'Original Phase', 'Back-annotated Phase');
hold off

% %% compare time-domain responses before & after back-annotation
% % plot time-domain response
% figure();
% hold on;
% plot(out1.tout, out1.sig_in);
% plot(out1.tout, out1.sig_out);
% plot(out2.tout, out2.sig_out);
% legend('Input', 'Output (Original)', 'Output (Back-annotated)');
% xlabel('Time (s)'); ylabel('Signal Amplitude');
% xlim([t_start t_stop]);
% hold off;

% %% get FFTs of time domain response
% 
% % calculate fft
% win = blackmanharris(N);
% % convert to voltage magnitude by scaling by 1/N
% fft_in = fft(out1.sig_in.*win, N)./N;
% fft_out1 = fft(out1.sig_out.*win, N)./N;
% fft_out2 = fft(out2.sig_out.*win, N)./N;
% 
% % calculate frequency axis
% f = Fs.*(0:1:(N - 1))./N;
% logf = log10(f);
% 
% figure();
% hold on;
% plot(logf, 20.*log10(abs(fft_in)));
% plot(logf, 20.*log10(abs(fft_out1)));
% plot(logf, 20.*log10(abs(fft_out2)));
% legend('Input FFT', 'Original Output FFT', 'Back-Annotated Output FFT');
% xlim([logf(2), log10(f(end)/2)]);
% title('FFT of Simulink Results');
% xlabel('Frequency (Hz)');
% ylabel('Magnitude (dB20)');
% hold off;

% close simulink model
close_system(mymodel, 0);
