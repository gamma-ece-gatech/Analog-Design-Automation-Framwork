%% 11.17.2024
% Testing the TT biquad's time-domain response.

clear; clc; 

cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\timedomain\ttbiquad";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 10e3; % transient input frequency in Hz
amplitude = 0.5;
N = 10000; % number of samples
t_start = 0;
t_stop = 2/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

%% closed loop:
% assign sources and sinks
% sine1 = SineSource('sine1', input_freq, 1e-3, 0.9, "voltage", mymodel);
pulse1 = PulseSource("pulse1", input_freq, amplitude, 0.5, 0.9, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 0, mymodel);

% generate TT biquad
tag = "LPF";
[H_biquad, L_biquad, soft_cell_array] = generate_TT_biquad(50e3, 1, 0.7, 10e6, tag, pulse1, 1, sig_out, 1, mymodel);
sum1 = soft_cell_array{1};
sum2 = soft_cell_array{2};
Av1 = soft_cell_array{3};
Av2 = soft_cell_array{4};

% finish routing simulink testbench
series_route(pulse1, 1, sig_in, 1, mymodel);

% add DC model to op-amps
% Av1.add_DC_model; Av2.add_DC_model;

% complete tf routing
if matches(tag, "LPF")
    series_route(Av2, 1, sig_out, 1, mymodel);
    [H, L] = connect_route_with_openloop({sum1, sum2, Av1, Av2}, sum1, 1, Av2, 1, Av1.tf.OutputName);
else
    series_route(Av1, 1, sig_out, 1, mymodel);
    [H, L] = connect_route_with_openloop({sum1, sum2, Av1, Av2}, sum1, 1, Av1, 1, Av1.tf.OutputName);
end
% [Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
% H_tf = tf(Hb, Ha);
% [Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
% L_tf = tf(Lb, La);

% view frequency-domain response using bode plots
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');
% figure()
% l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(l,'FreqUnits','Hz');

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't' );

% figure();
% hold on
% plot(out1.tout, out1.sig_out);
% plot(out1.tout, out1.sig_in);
% legend('sig_out', 'sig_in');
% xlabel('Time (s)');
% ylabel('Signal (V)');
% hold off
% close_system(mymodel, 0); return;

%% netlist automation
% dump = dump + "\" + tag;

% create netlist
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av1.PDK);
netlist_pulse = netlist_soft_cell_gen(pulse1, netlist_top, dump);
netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_Av2 = netlist_soft_cell_gen(Av2, netlist_top, dump);
netlist_sum1 = netlist_soft_cell_gen(sum1, netlist_top, dump);
netlist_sum2 = netlist_soft_cell_gen(sum2, netlist_top, dump);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av1, 1, Av1.dst_blocks{1}.net, 1, dump);
netlist_cmfb2 = netlist_cmfb_gen(netlist_top, Av2, 1, Av2.dst_blocks{1}.net, 1, dump);

% specify simulation type
if matches(tag, "LPF")
    [ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum1.src_blocks{1}.net, Av2.dst_blocks{1}.net, netlist_top, dump);
else
    [ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum1.src_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_top, dump);
end
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum1, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Av1, netlist_top, dump);
[ocn4, net4, data4] = ocn_extract_oppoint("gm", Av2, netlist_top, dump);
[ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase(sum1.dst_blocks{1}.net, Av1.dst_blocks{1}.net, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase(sum2.dst_blocks{1}.net, Av2.dst_blocks{1}.net, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_BW_fnd_GBW(Av1.src_blocks{1}.net, Av2.dst_blocks{1}.net, netlist_top, dump);
[ocn8, net8, data8] = ocn_extract_loop_BW_fnd_GBW(sum2, netlist_top, dump);
[ocn10, net10, data10] = ocn_extract_caps(Av1, netlist_top, dump);
[ocn11, net11, data11] = ocn_extract_caps(Av2, netlist_top, dump);
[ocn12, net12, data12] = ocn_plot_tran_response(10e-9, t_stop, Av2.dst_blocks{1}.net, netlist_top, dump);
[ocn13, net13, data13] = ocn_plot_tran_response(10e-9, t_stop, pulse1.dst_blocks{1}.net, netlist_top, dump);
nets = {net1, net2, net3, net4, net5, net6, net7, net8, net10, net11, net12, net13};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8, ocn10, ocn11, ocn12, ocn13};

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

% figure()
% title("Netlist vs. Model Original (Open-Loop)")
% hold on
% yyaxis left
% plot(loop_slog, loopgain_mag);
% plot(loop_slog, squeeze(sim_mag_loop));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(loop_slog, loopgain_phase);
% plot(loop_slog, squeeze(sim_phase_loop));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
% hold off
% 
% figure()
% title("Netlist vs. Model Original (Closed-Loop)")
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

%% back-annotation
gm_Av1 = post_extract_oppoint(fullfile(dump, data3));
gm_Av2 = post_extract_oppoint(fullfile(dump, data4));

gain_Av1 = post_extract_DC_gain(fullfile(dump, data5_mag));
gain_Av2 = post_extract_DC_gain(fullfile(dump, data6_mag));

Rs_Av1 = gain_Av1/gm_Av1;
Rs_Av2 = gain_Av2/gm_Av2;

[Cin_Av1, Cout_Av1, Cs_Av1] = post_extract_caps(fullfile(dump, data10));
[Cin_Av2, Cout_Av2, Cs_Av2] = post_extract_caps(fullfile(dump, data11));

% call back-annotation functions
Av1.backannotate_gm_OTA(gm_Av1);
Av2.backannotate_gm_OTA(gm_Av2);
Av1.backannotate_Rs(Rs_Av1);
Av2.backannotate_Rs(Rs_Av2);
Av1.backannotate_inherent_Cin(Cin_Av1);
Av1.backannotate_inherent_Cout(Cout_Av1);
Av1.backannotate_Cs(Cs_Av1);
Av2.backannotate_inherent_Cin(Cin_Av2);
Av2.backannotate_inherent_Cout(Cout_Av2);
Av2.backannotate_Cs(Cs_Av2);

% reroute system
% complete tf routing
if matches(tag, "LPF")
    [H, L] = connect_route_with_openloop({sum1, sum2, Av1, Av2}, sum1, 1, Av2, 1, Av1.tf.OutputName);
else
    [H, L] = connect_route_with_openloop({sum1, sum2, Av1, Av2}, sum1, 1, Av1, 1, Av1.tf.OutputName);
end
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

% figure()
% title("Netlist vs. Model Back-annotated (Open-Loop)")
% hold on
% yyaxis left
% plot(loop_slog, loopgain_mag);
% plot(loop_slog, squeeze(sim_mag_loop_BA));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(loop_slog, loopgain_phase);
% plot(loop_slog, squeeze(sim_phase_loop_BA));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
% hold off
% 
% figure()
% title("Netlist vs. Model Back-annotated (Closed-Loop)")
% hold on
% yyaxis left
% plot(slog, gain_mag);
% plot(slog, squeeze(sim_mag_BA));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(slog, gain_phase);
% plot(slog, squeeze(sim_phase_BA));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
% hold off

%% comparing model with & without back-annotation
% figure()
% title("With vs. Without Back-annotation (Closed Loop)")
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
% 
% figure()
% title("With vs. Without Back-annotation (Open Loop)")
% hold on
% yyaxis left
% plot(loop_slog, squeeze(sim_mag_loop));
% plot(loop_slog, squeeze(sim_mag_loop_BA));
% ylabel("Magnitude (dB)");
% yyaxis right
% plot(loop_slog, squeeze(sim_phase_loop));
% plot(loop_slog, squeeze(sim_phase_loop_BA));
% ylabel("Phase (deg)");
% xlabel("Log Frequency (Hz)");
% legend('Original Gain', 'Back-annotated Gain', 'Original Phase', 'Back-annotated Phase');
% hold off

%% compare time-domain responses before & after back-annotation
% plot time-domain response
% figure();
% hold on;
% plot(out1.tout, out1.sig_in);
% plot(out1.tout, out1.sig_out);
% plot(out2.tout, out2.sig_out);
% legend('Input', 'Output (Original)', 'Output (Back-annotated)');
% xlabel('Time (s)'); ylabel('Signal Amplitude');
% xlim([(t_stop - 2/input_freq) t_stop]);
% hold off;

%% compare time-domain responses before & after back-annotation
% get time-domain waveform from simulation
[waveform_in, tin] = post_plot_tran_response(fullfile(dump, data13));
[waveform_out, tout] = post_plot_tran_response(fullfile(dump, data12));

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
xlim([(t_stop - 1/input_freq) t_stop]);
title('Output Waveform Comparison');
hold off;

%% get FFTs of time domain response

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
