%% 08.26.2024
% Testing normal sumblk implementation

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\bias\normal_sumblk";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 1e3; % transient input frequency in Hz
Fs = 5000; % number of samples
t_start = 0;
t_stop = 3/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

% assign sources and sinks
sine1 = SineSource("sine1", input_freq, 1e-3, 2.5, "voltage", mymodel);
sig_in = CVProbeSink('sig_in', 'voltage', 0, mymodel);
sig_out = CVProbeSink('sig_out', 'voltage', 10e-12, mymodel);
sig_out.set_VICM(2.5); % set VOCM

% %% testing current adder: gm(x2)-integ
% % create soft cells
% Gm1 = GmClass("Gm1", 0.0013*(2/3), 200, -1, 0, mymodel);
% Gm2 = GmClass("Gm2", 0.0013*(1/3), 200, -1, 0, mymodel);
% integ1 = integClass("integ1", 1/(3e-12), 20, 6e7, 10e-12, mymodel);
% 
% % route input & output ports
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Gm1, 1, mymodel);
% series_route(sine1, 1, Gm2, 1, mymodel);
% series_route(integ1, 1, sig_out, 1, mymodel);
% 
% % add Gm1 & Gm2 and feed to integ1
% curr_sum = sumblk_route_current("curr_sum", "+", 1e3, Gm1, 1, Gm2, 1, integ1, 1, mymodel);
% 
% % complete tf routing
% H = connect_route({Gm1, Gm2, curr_sum, integ1}, Gm1, 1, integ1, 1);
% close_system(mymodel, 0);
% return

%% testing voltage adder: av(x2)
% create soft cells
Av1 = AvClass("Av1", 100, 1e7, 10e-12, mymodel);
Av2 = AvClass("Av2", 100, 1e7, 10e-12, mymodel);
Av2.set_VOCM(2.5);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Av1, 1, mymodel);
series_route(sine1, 1, Av2, 1, mymodel);

% add Av1 & Av2 and feed to output
volt_sum = sumblk_route_voltage("volt_sum", "+", Av1, 1, 1, Av2, 1, 2, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Av1, Av2, volt_sum}, Av1, 1, volt_sum, 1); 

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
legend('Input 1', 'Output');
xlabel('Time (s)'); 
ylabel('Signal Amplitude');
title('Time Domain Response');
xlim([t_start t_stop]);
hold off;

% close simulink environment
% close_system(mymodel, 0);
