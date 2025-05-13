%% 07.10.2024
% Testing netlist automation.

clear; clc; 

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump";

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

% create soft cells
Gm1 = GmClass("Gm1", 1.88e-4, 100, -1, 0, mymodel);
integ1 = integClass("integ1", 1/(3e-12), 20, 3e7, 10e-12, mymodel);

% route Gm & integrator in series
series_route(Gm1, 1, integ1, 1, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(integ1, 1, sig_out, 1, mymodel);

% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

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

%% netlist automation
netlist_Gm1 = netlist_soft_cell_gen(Gm1, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, dump);
netlist_top = netlist_top_level_gen(1e5, 0.01, 5, 0, 10e-12, dump);
netlist_series_route(netlist_top, "Gm1", netlist_Gm1, "integ1", netlist_integ1, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1.chart, 1, dump);

% ocn1 = ocn_extract_Rout("voutp", netlist_top, dump);
ocn2 = ocn_extract_oppoint("gm", "integ1", netlist_top, dump);

%% post-simulation extraction
textfile1 = fullfile(dump, "dB_voutp.txt");
[Rout_integ1, Cout_integ1] = post_extract_Rout(textfile1);

textfile2 = fullfile(dump, "dB_Gm1_integ1_p.txt");
[Rout_Gm1, Cout_Gm1] = post_extract_Rout(textfile2);

%% back-annotation
% store original values
gm_Gm1_orig = Gm1.Gm;
gm_integ1_orig = integ1.Gm;
Rout_Gm1_orig = Gm1.Rout;
Rout_integ1_orig = integ1.Rout;

% back-annotate Gm & Rout
Gm1.backannotate_Rout(Rout_Gm1);
integ1.backannotate_Rout(Rout_integ1);
Gm1.backannotate_Gm(0.0002185091);
integ1.backannotate_Gm(0.002110911);

%% re-run simulation
% complete tf routing
H = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

% view frequency-domain response using bode plots
figure()
h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
setoptions(h,'FreqUnits','Hz');

% % run Simulink time-domain simulation & retrieve results
% out = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't'); 

% % plot time-domain response
% figure();
% hold on;
% plot(out.tout, out.sig_in);
% plot(out.tout, out.sig_out);
% legend('Input', 'Output');
% xlabel('Time (s)'); 
% ylabel('Signal Amplitude');
% title('Time Domain Response');
% xlim([t_start t_stop]);
% hold off;

return

%% compare bode plots
figure()
hold on
title('Back-annotation Comparison - Phase');
plot(log(wout1./2./pi), squeeze(phase1));
plot(log(wout2./2./pi), squeeze(phase2));
legend('Original Model', 'Post-Backannotation');
xlabel('Log Frequency (Hz)');
ylabel('Phase (deg)');
hold off

figure()
hold on
title('Back-annotation Comparison - Magnitude');
plot(log(wout1./2./pi), squeeze(20*log10(mag1)));
plot(log(wout2./2./pi), squeeze(20*log10(mag2)));
legend('Original Model', 'Post-Backannotation');
xlabel('Log Frequency (Hz)');
ylabel('Magnitude (dB)');
hold off




