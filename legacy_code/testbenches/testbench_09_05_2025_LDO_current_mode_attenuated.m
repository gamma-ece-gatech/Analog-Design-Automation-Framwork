%% 09.05.2025
% Simplified version of LDO model (current-mode) testbench

clear; clc; 
%% TO DO: CHANGE THIS TO YOUR OWN PATH
cd 'C:\Users\sandr\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'LDO_model';
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% input parameters
Fs = 20000; % number of samples
input_freq = 1e4;
amplitude = 0.5;
t_start = 0;
t_stop = 1000/input_freq;
t = linspace(t_start, t_stop, Fs); % time interval
tstep = t(2) - t(1);

vin_freq = 0; vin_amp = 0; vin_vcm = 1.8;
vref_freq = 0; vref_amp = 0; vref_vcm = 1.2;
CL = 10e-12;

% Sp:
vdo = 0.3; io_nom = 10e-3; io_max = 0.1; Rpo_max = 20; Gpo_min = 0.05; VGS_max = 0.5;
% Mv: 
Av_min = 23.75; GBW_min = 2.7e9; fnd_min = 100e6; 
% beta:
vocm = 1.5; iQ = 5e-6; GBW = 37e6;
% Co:
Co = 5e-6; ESR = 0.1;

%% create system
% create soft cells
vin = SineSource("vin", vin_freq, vin_amp, vin_vcm, "voltage", 0, mymodel);
vref = SineSource("vref", vref_freq, vref_amp, vref_vcm, "voltage", 0, mymodel);
vout_probe = IVSink("vout_probe", "voltage", vocm/io_nom, CL, 0, mymodel);
vin_probe = IVSink("vin_probe", "voltage", 0, 0, 0, mymodel);

Sp = GpClass("Sp", vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
Mv = MvClass("Mv", Av_min, GBW_min, fnd_min, Sp.Cin(1), mymodel);
beta = PassiveAvClass("beta", vref_vcm/vocm, vref_vcm, iQ, 0, CL, 0, mymodel);
Co = integCoIVClass("Co", Co, ESR, mymodel);

% route LDO blocks
series_route(vref, 1, Mv, 2, mymodel);
series_route(Mv, 1, Sp, 1, mymodel);
series_route(vin, 1, Sp, 2, mymodel);
series_route(Sp, 1, Co, 1, mymodel);
series_route(Co, 1, beta, 1, mymodel);
series_route(beta, 1, Mv, 1, mymodel);

% finish routing simulink testbench
series_route(Co, 1, vout_probe, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({beta, Co, Mv, Sp}, Sp, 2, Co, 1, Mv.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

%% bode plot of frequency response
figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h, 'FreqUnits', 'Hz');

figure()
l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
setoptions(l, 'FreqUnits', 'Hz');

% get phase margin
[~, PM, ~, omega_pm] = margin(L_tf);
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

%% run Simulink time-domain simulation & retrieve results
add_block('simulink/Math Operations/Sum', mymodel + "/Load Dumper");
set_param(mymodel + "/Load Dumper", 'Inputs', "|+-");
add_block('simulink/Sources/Pulse Generator', mymodel + "/iLD");
set_param(mymodel + "/iLD", 'PulseType', 'Time based');
set_param(mymodel + "/iLD", 'TimeSource', 'Use simulation time');
set_param(mymodel + "/iLD", 'Period', num2str(1/(input_freq)));
set_param(mymodel + "/iLD", 'PulseWidth', '50');
set_param(mymodel + "/iLD", 'Amplitude', num2str(amplitude));
delete_line(mymodel, "Sp/1", "Co/1");
delete_line(mymodel, "vin/1", "vin_probe/1");
add_line(mymodel, "Sp/1", "Load Dumper/1");
add_line(mymodel, "iLD/1", "Load Dumper/2");
add_line(mymodel, "Load Dumper/1", "Co/1");
add_line(mymodel, "iLD/1", "vin_probe/1");
Simulink.BlockDiagram.arrangeSystem(mymodel);

% run simulink simulation
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% out1 = sim(mymodel, 'StopTime', num2str(t_stop));
% [vout_tran, tvout] = post_plot_tran_response(fullfile(dump, data10), 0);
% [vin_tran, tvin] = post_plot_tran_response(fullfile(dump, data11), 0);

% plot simulink results
figure()
title("Transient Response: I_{load}")
hold on
plot(out1.tout, out1.vin_probe);
%plot(tvin, vin_tran);
ylabel("Load Dump (A)");
xlabel("Time (s)");
%legend('Simulink', 'Netlist');
xlim([out1.tout(19900), out1.tout(end)]);
hold off

figure()
title("Transient Response: Vout")
hold on
plot(out1.tout, out1.vout_probe);
%plot(tvout, vout_tran);
ylabel("Signal (V)");
xlabel("Time (s)");
%legend('Simulink', 'Netlist');
xlim([out1.tout(19900), out1.tout(end)]);
hold off

%% close simulink model
% close_system(mymodel, 0);
