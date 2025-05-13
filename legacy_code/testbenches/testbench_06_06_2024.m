%% 06.10.2024
% New direction: using soft cells to design real circuits.
% Gm-C stage with active integrator

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

%% initialize testbench
mymodel = 'temp_workspace';
open_system(new_system(mymodel)); % create new simulink file programmatically

%% building the linear system programmatically
% ISSUE: input referred noise of Gm1 makes the simulation take
% forever. this doesn't depend on dt it seems. Without t specified,
% Simulink wants to take 2 million tsteps to solve this?? But even
% with t specified, it still takes forever.
% Reducing Gm1's BW will fix speed things up significantly

%% GM-C TESTBENCH
% assign sources and sinks
sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(2.5); % set VOCM

% create soft cells
Gm1 = GmClass("Gm1", 6.28e-4, 500, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 20, 3e5, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

%% TWO-STAGE AV TESTBENCH
% % assign sources and sinks
% sine1 = SineSource("sine1", input_freq, 0.2, 2.5, "voltage", mymodel);
% sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
% sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
% % sig_out.set_VICM(2.5); % set VOCM
% 
% % create soft cells
% Av1 = AvClass("Av1", -0.666667, 100e6, 10e-12, mymodel);
% 
% % finish routing simulink testbench
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Av1, 1, mymodel);
% series_route(Av1, 1, sig_out, 1, mymodel);
% 
% % complete tf routing
% H = connect_route({Av1}, Av1, 1, Av1, 1);
% 
% % test DC model
% % Av1.add_DC_model;

% view frequency-domain response using bode plots
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');

% run Simulink time-domain simulation & retrieve results
out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't'); 

% plot time-domain response
figure();
hold on;
plot(out.tout, out.sig_in);
plot(out.tout, out.sig_out);
% plot(out.tout, out.gain);
% plot(out.tout, out.probe1);
% plot(out.tout, out.probe2);
% plot(out.tout, out.probe3)
legend('Input', 'Output', 'Gain');
xlabel('Time (s)'); ylabel('Signal Amplitude');
title('Time Domain Response');
xlim([t_start t_stop]);
hold off;

return;

% plot time-domain noise response
figure();
plot(out.tout, out.noise_probe);
xlabel('Time (s)'); ylabel('Signal Amplitude');
title('Noise');
xlim([t_start t_stop]);
% is the avg power of noise really 0 as it should be?
mean(out.noise_probe, 'all')
