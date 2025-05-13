%% 07.24.2024
% Testing various subroutines for each soft cell class.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

%% Gm cell + BW
% % assign sources and sinks
% sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
% sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
% sig_out = CVProbeSink('sig_out', 'current', 10e-12, mymodel);
% sig_out.set_VICM(2.5); % set VOCM
% 
% % create soft cells
% Gm1 = GmClass("Gm1", 1.88e-4, 20, -1, 0, mymodel);
% 
% % finish routing simulink testbench
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Gm1, 1, mymodel);
% series_route(Gm1, 1, sig_out, 1, mymodel);
% 
% old_Cin = Gm1.Cin; old_BW = Gm1.BW; old_Rout = Gm1.Rout; old_Cout = Gm1.Cout; old_chart = Gm1.chart;
% 
% % complete tf routing
% H = connect_route({Gm1}, Gm1, 1, Gm1, 1);

%% Av cell + fs + fout
% % assign sources and sinks
% sine1 = SineSource("sine1", input_freq, 1e-4, 2.5, "voltage", mymodel);
% sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
% sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
% sig_out.set_VICM(2.5); % set VOCM
% 
% % create soft cells
% Av1 = AvClass("Av1", -100, 1e7, 10e-12, mymodel);
% 
% % finish routing simulink testbench
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Av1, 1, mymodel);
% series_route(Av1, 1, sig_out, 1, mymodel);
% 
% old_Cin = Av1.Cin; old_BW = Av1.fs; old_fnd = Av1.fout; old_Rout = Av1.Rout; old_Cout = Av1.Cout; old_chart = Av1.chart;
% 
% % complete tf routing
% H = connect_route({Av1}, Av1, 1, Av1, 1);

%% integ cell + Rm + BW + fnd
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

old_Rout = integ1.Rout; old_Cout = integ1.Cout; old_fnd = integ1.fnd; old_BW = integ1.BW; old_Rin = integ1.Rin; old_Cin = integ1.Cin; old_Av = integ1.Av;

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

return

%% time & freq domain plots
% view frequency-domain response using bode plots
figure()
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
xlabel('Time (s)'); 
ylabel('Signal Amplitude');
title('Time Domain Response');
xlim([t_start t_stop]);
hold off;
