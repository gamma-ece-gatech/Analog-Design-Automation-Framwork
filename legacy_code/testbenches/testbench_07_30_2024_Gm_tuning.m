%% 07.25.2024
% Testing netlist automation - tuning knobs.
% For Gm-C cell.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\Gm_C_tuning";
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

% create soft cells
Gm1 = GmClass("Gm1", 1.88e-4, 100, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 20, 3e7, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

% % Gm only
% sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
% sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
% sig_out = CVProbeSink('sig_out', 'current', 10e-12, mymodel);
% sig_out.set_VICM(2.5); % set VOCM
% Gm1 = GmClass("Gm1", 1.88e-4, 100, -1, 0, mymodel);
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Gm1, 1, mymodel);
% series_route(Gm1, 1, sig_out, 1, mymodel);
% H = connect_route({Gm1}, Gm1, 1, Gm1, 1);

% view frequency-domain response using bode plots
s = 10.*logspace(1, 9); w = s.*2.*pi;
[sim_mag, sim_phase, sim_w] = bode(H, w);
s_log = log10(s);
sim_mag = 20.*log10(sim_mag);

%% tuning!
% Gm1.tune_selfgain(100);
old_BW = integ1.BW; old_Rout = integ1.Rout; old_chart = integ1.chart;
old_Cin = integ1.Cin; old_inherent_Cin = integ1.inherent_Cin;
integ1.tune_Gm(2*integ1.Gm);

% re-evaluate bode function
H2 = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

% H2 = connect_route({Gm1}, Gm1, 1, Gm1, 1);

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
