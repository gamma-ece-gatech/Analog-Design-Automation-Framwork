%% 08.09.2024
% Testing bias optimization code.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\bias";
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

%% gm-integ testbench
% create soft cells
Gm1 = GmClass("Gm1", 0.0013, 250, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 20, 6e7, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
close_system(mymodel, 0);

%% av testbench
% % create soft cells
% Av1 = AvClass("Av1", 100, 1e7, 10e-12, mymodel);
% 
% % finish routing simulink testbench
% series_route(sine1, 1, sig_in, 1, mymodel);
% series_route(sine1, 1, Av1, 1, mymodel);
% series_route(Av1, 1, sig_out, 1, mymodel);
% 
% % complete tf routing
% H = connect_route({Av1}, Av1, 1, Av1, 1);
% 
% % view frequency-domain response using bode plots
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h,'FreqUnits','Hz');

%% netlist automation
dump = dump + "\Gm1";
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_series_route(netlist_top, "Gm1", "integ1", dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1.chart, -1, dump);

% dump = dump + "\Av1";
% netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
% netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
% netlist_cmfb = netlist_cmfb_gen(netlist_top, Av1.chart, 1, dump);

% produce optimization shellscript
% [bias_tcsh, bias_spectre, bias_ocn] = optimize_bias_gradient_descent(2, 3, 0.01, Gm1, netlist_Gm1, netlist_top, dump);
[bias_tcsh, bias_spectre, bias_ocn] = optimize_bias_pattern_search(2.5, 2.5, 2, 0.1, Gm1, netlist_Gm1, netlist_top, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...

% close simulink environment
close_system(mymodel, 0);
