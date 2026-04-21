%% 1.27.2026
% Simulating DACs

clear; clc;
cd 'C:\Users\sandr\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'DAC_model';
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
% open_system(new_system(mymodel)); % create new simulink file programmatically
open_system(mymodel);

%% simulation parameters
Fs = 10000; % number of samples
fin = 1e3;
amplitude = 1;
t_start = 0;
t_stop = 20/fin;
t = linspace(t_start, t_stop, Fs); % time interval
t_step = t(2) - t(1);
netlist_only = 1;
N = 3;

%% create system
% create soft cells
% bDAC = BinarySumClass("bDAC", N, mymodel);
% tDAC = ThermoSumClass("tDAC", N, mymodel);

%% rerun simulink simulation
% out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
out = sim(mymodel);

figure()
hold on
title('DAC Characteristic Curves');
plot(out.binary_out.data);
plot(out.thermo_out.data);
legend("Binary", "Thermo")
ylabel("Vout");
xlabel("Vin");
hold off

%% close simulink model
% close_system(mymodel, 0);