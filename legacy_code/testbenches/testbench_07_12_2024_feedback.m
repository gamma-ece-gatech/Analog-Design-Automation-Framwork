%% 07.12.2024
% Testing summation block + loading effects.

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

%% 2xGM-C TESTBENCH >> no feedback summation
% % assign sources and sinks
% sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
% sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
% sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
% sig_out.set_VICM(2.5); % set VOCM
% 
% % create soft cells
% Gm1 = GmClass("Gm1", 6.28e-4, 500, -1, 0, mymodel);
% Gm2 = GmClass("Gm2", 6.28e-4, 500, -1, 0, mymodel);
% integ1 = integClass("integ1", 1/(3e-12), 20, 3e5, 10e-12, mymodel);
% 
% % add Gm1 & Gm2 to integ1
% sum1 = sumblk_route("sum1", "+", Gm1, 1, Gm2, 1, integ1, 1, mymodel);
% 
% % finish routing simulink testbench
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Gm1, 1, mymodel);
% series_route(sine1, 1, Gm2, 1, mymodel);
% series_route(integ1, 1, sig_out, 1, mymodel);
% 
% % complete tf routing
% H = connect_route({Gm1, Gm2, integ1, sum1}, Gm1, 1, integ1, 1);

%% CLOSED LOOP GM-C + voltage buffer >> feedback summation
% assign sources and sinks
sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(2.5);

% create soft cells
Gm1 = GmClass("Gm1", 6.28e-4, 500, -1, 0, mymodel);
integ1 = integClass("integ1", -1/(3e-12), -20, 3e5, 10e-12, mymodel);
beta = AvClass("beta", 0.666667, 10e6, 0, mymodel);
Av1 = AvClass("Av1", 1, 100e6, 10e-12, mymodel);

% route Gm1 & integ1 in series
series_route(Gm1, 1, integ1, 1, mymodel);
series_route(integ1, 1, beta, 1, mymodel);

return

% create feedback
sum1 = sumblk_route("sum1", "+", sine1, 1, beta, 1, Gm1, 1, mymodel);

% finish routing simulink testbench
series_route(integ1, 1, Av1, 1, mymodel);
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Av1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1, sum1, beta, Av1}, sum1, 1, Av1, 1);

%% SIMULATION & PLOTTING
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
legend('Input', 'Output');
xlabel('Time (s)'); ylabel('Signal Amplitude');
title('Time Domain Response');
xlim([t_start t_stop]);
hold off;
