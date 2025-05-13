%% 07.27.2024
% Testing netlist automation - tuning knobs.
% For Av cell.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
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
Av1 = AvClass("Av1", 500, 1e6, 10e-12, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Av1}, Av1, 1, Av1, 1);

% view frequency-domain response using bode plots
s = 10.*logspace(1, 9); w = s.*2.*pi;
[sim_mag, sim_phase, sim_w] = bode(H, w);
s_log = log10(s);
sim_mag = 20.*log10(sim_mag);

old_Av = Av1.Av; old_Av1 = Av1.Rs*Av1.gm_OTA; old_Av2 = Av1.gm_buffer*Av1.Rout;
old_fs = Av1.fs; old_fout = Av1.fout;
old_gm_OTA = Av1.gm_OTA; old_gm_buffer = Av1.gm_buffer;
old_Rout = Av1.Rout; old_Cout = Av1.Cout; old_Cin = Av1.Cin;
old_chart = Av1.chart;

%% tuning!
% Av1.tune_gm_OTA(1e-4);
% Av1.tune_Cs(1e-12);
Av1.tune_gm_buffer(old_gm_buffer*10);

% re-evaluate bode function
H2 = connect_route({Av1}, Av1, 1, Av1, 1);

% view frequency-domain response using bode plots
[sim_mag_2, sim_phase_2, sim_w_2] = bode(H2, w);
sim_mag_2 = 20.*log10(sim_mag_2);

%% bode comparison (post-tuning)
figure()
title("Original vs. Tuned Soft Cell Model")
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
legend("Original", "Tuned", "Original", "Tuned");
xlim([s_log(1), s_log(end)])
hold off
