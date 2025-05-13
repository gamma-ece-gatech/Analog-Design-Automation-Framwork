%% 12.16.2024
% Testing the first-try LDO model.

clear; clc; 

cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\timedomain\triode_backannotation";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% initializing testbench
% specify time-domain input signal
input_freq = 10e3; % transient input frequency in Hz
amplitude = 0.01;
N = 50000; % number of samples
t_start = 0;
t_stop = 4/input_freq;
t = linspace(t_start, t_stop, N); % time interval
tstep = t(2) - t(1);
Fs = 1/tstep;

%% LDO system
% specification
vdd = 1.8; vref = 0.45;
io = 100e-6; vo = 0.9; 
b = vref/vo;
vdo = 0.2;

% assign sources and sinks
vr = SineSource("vr", 0, 0, vref, "voltage", mymodel);
vin = SineSource("vin", input_freq, amplitude, vdd, "voltage", mymodel);
sig_in = IVSink('sig_in', 'voltage', 0, 0, mymodel);
% sig_ref = IVSink('sig_ref', 'voltage', 0, 0, mymodel);
sig_out = IVSink('sig_out', 'voltage', 0, 10e-12, mymodel);

% create LDO blocks
beta = AvClass("beta", 0.5, 1e7, 0, 0, 0, 10000, 0, mymodel);
Rz = RzClass("Rz", vo/io, beta.Rin, mymodel);
Gt = GtClass("Gt", vdo, io, mymodel);
Mv = MvClass("Mv", 100, 1e7, 5e-12, Gt.Cin, mymodel);

% route LDO blocks
series_route(vr, 1, Mv, 1, mymodel);
series_route(Mv, 1, Gt, 1, mymodel);
series_route(vin, 1, Gt, 2, mymodel);
series_route(Gt, 1, Rz, 1, mymodel); 
series_route(Rz, 1, beta, 1, mymodel);
series_route(beta, 1, Mv, 2, mymodel);

% finish routing simulink testbench
series_route(vin, 1, sig_in, 1, mymodel);
series_route(Rz, 1, sig_out, 1, mymodel);
% series_route(vr, 1, sig_ref, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({beta, Rz, Mv, Gt}, Gt, 1, Rz, 1, Rz.tf.OutputName);
% close_system(mymodel, 0); return; 

[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

% get phase margin
[~, PM, ~, omega_pm] = margin(L_tf);
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

%% bode plot of frequency response
figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h, 'FreqUnits', 'Hz');

figure()
l = bodeplot(L, {(10*2*pi), ((10e9)*2*pi)});
setoptions(l, 'FreqUnits', 'Hz');

%% run Simulink time-domain simulation & retrieve results
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% out1 = sim(mymodel, 'StopTime', num2str(t_stop));

figure()
title("Simulink Results")
hold on
plot(out1.tout, out1.sig_in);
plot(out1.tout, out1.sig_out);
ylabel("Signal (V)");
xlabel("Time (s)");
hold off

figure()
title("Simulink Results - Zoomed In")
hold on
yyaxis left
plot(out1.tout, out1.sig_in, "LineStyle", "-");
ylabel("Input (V)");
ylim([sig_in.VICM - amplitude, sig_in.VICM + amplitude]);
yyaxis right
plot(out1.tout, out1.sig_out, "LineStyle", "-");
ylabel("Output (V)");
xlabel("Time (s)");
ylim([sig_out.VICM - amplitude/2, sig_out.VICM + amplitude/2]);
xlim([3/input_freq 4/input_freq]);
hold off

% close simulink model
% close_system(mymodel, 0);