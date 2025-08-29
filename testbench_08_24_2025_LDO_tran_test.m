%% 08.29.2025
% Simulating LDO transient response

clear; clc; 
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'LDO_model_v1';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\dump";
open_system(mymodel);

%% input parameters
Fs = 10000; % number of samples
frequency = 1e3;
amplitude = -0.5;
t_start = 0;
t_stop = 100/frequency;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

% create sine source block in simulink
block_name = mymodel + "/vin";
set_param(block_name, 'Period', num2str(1/frequency));
set_param(block_name, 'Amplitude', num2str(amplitude));

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% out1 = sim(mymodel, 'StopTime', num2str(t_stop));
range = 9000:1:10000;
tout = out1.tout(range);

figure()
title("Simulink Results")
hold on
plot(tout, out1.vin_probe(range));
plot(tout, out1.vout_probe(range));
xlim([tout(1), tout(end)]);
ylabel("Signal (V)");
xlabel("Time (s)");
hold off

figure()
title("Simulink Results - Zoomed In")
hold on
yyaxis left
plot(tout, out1.vin_probe(range));
ylabel("Input (V)");
ylim([min(out1.vin_probe(range)), max(out1.vin_probe(range))]);
yyaxis right
plot(tout, out1.vout_probe(range));
ylabel("Output (V)");
xlabel("Time (s)");
ylim([min(out1.vout_probe(range)), max(out1.vout_probe(range))]);
xlim([tout(1), tout(end)]);
hold off

%% close simulink model
close_system(mymodel, 0);
