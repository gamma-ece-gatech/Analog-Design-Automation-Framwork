%% 2/12/2026
% Automated monte-carlo simulations

clear; clc;
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

[possible, sizing_chart] = evaluate_clkComp_miyahara(2e-9, 2e-3, 500e-15, "TSMC_65nmLP_lvt");
sizing_chart

% comp = ClkCompClass(unique_name, tp_min, max_offset, expected_CL, path) 