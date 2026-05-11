%% Sample script for two-stage Miller-compensated amplifier
% % 4/22/2026
% This script uses the soft cell model to build and simulate a
% two-stage operational transconductance amplifier (OTA). The soft cell
% model simulates frequency response by having each soft cell contain a tf
% object property that defines that soft cell's transfer function, and
% each soft cell corresponds with a Simulink block that can be used to
% predict the time-domain response.

% This script walks through building the OTA with the soft cell model
% and using it to predict the AC response and transient respnose. 
% Additionally, the soft cell model generates a spectre netlist with 
% initial sizing estimations afterwards, and also provides spectre scripts
% that can be used to run spectre simulations using tcsh. 

% Preparing workspace:
clear; clc; fclose('all'); % clear workspace and close all files

% Navigate into analog automation project path
cd 'C:\Users\sandr\Dropbox\brick\Documents\MATLAB\analog_automation_project';

% Add subfolders containing function definitions and Simulink library to
% the MATLAB path as well. 
addpath(genpath('analog_auto_functions'));
addpath('analog_soft_cell_library');

% Only show custom warnings, which contain the label SoftCells:general
warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
% Initialize testbench parameters
amplitude = 0.9; % input sinusoid amplitude (V)
Fin = 10e3; % input frequency (Hz)
VCM = 0.9; % common-mode input level (V)
CL = 10e-12; % expected output load (F)
Tstop = 5/Fin; % simulation stop time
N = 2000; % number of simulation steps
t = linspace(0, Tstop, N); % simulation time steps

% Amplifier specifications:
Av_total = 100; % minimum gain
GBW = 10e6; % minimum gain-bandwidth product
Cc = 1e-12; % desired value for miller capacitance

% Initialize soft cell parameters
% The following parameters are used to perform initial sizing.
% These parameters constrain the performance each soft cell can achieve by
% making them obey realistic design trade-offs:
Gm_min = GBW*2*pi*Cc;
Av1_min = 10;
K = 1/Cc;
Av2_min = 10;
fnd_min = 3*GBW;

%% CREATE SOFT CELL MODEL
% Initalize Simulink model file:
mymodel = "OTA_sample_design"; % name for Simulink model file
try
    open_system(new_system(mymodel)); % create new simulink file programmatically
catch
    % If a file with the same name is already open, delete it and open a
    % new clean model file.
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

% Initialize soft cells using class constructors found in
% analog_auto_functions/class_constructors:

% Input sinusoidal source
sine1 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);

% Probes to look at transients in Simulink. These probes also simulate
% output loading. 
in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, mymodel);
out_sink = IVSink("out_sink", "voltage", Inf, CL, 1, mymodel);

% Two-stage amplifier. First stage is an OTA (Gm); second stage is an
% integrator (integIVz). integIVzClass/integIVoClass can be chosen because
% the input is current-type and the output is voltage-type. integIVz is
% chosen over integIVo because integIVo puts extra effort into ensuring low
% output impedance, which is not necessary to only drive a capacitive load
% CL. 
integ1 = integIVzClass("integ1", K, Av2_min, fnd_min, CL, 1, mymodel);
Gm1 = GmClass("Gm1", Gm_min, Av1_min, 0, integ1.Cout, mymodel);

% Route the soft cells together:
series_route(sine1, 1, in_sink, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(Gm1, 1, integ1, 1, mymodel);
series_route(integ1, 1, out_sink, 1, mymodel);

% Complete routing with connect, checking that common-mode voltage levels
% are predicted to match at each port. There's no need to include the input
% source or the probes here. We can also specify the input and output ports
% to calculate the AC response.
H = connect_route({integ1, Gm1}, Gm1, 1, integ1, 1);

% Plot the bode response for the system response (H):
figure()
ac = bodeplot(H);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
grid on

% Find the bandwidth, GBW, and dcgain from the predicted AC response:
ac_BW = bandwidth(H)/2/pi;
ac_GBW = getGainCrossover(H, 1)/2/pi;
ac_Av = dcgain(H);
fprintf("Predicted AC response:\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", num2spectre(ac_BW), num2spectre(ac_GBW), num2spectre(20*log10(ac_Av)));

% % Plot the pole-zero map of the predicted AC response:
% figure()
% pzplot(H);
% grid on

% %% SIMULATE TRANSIENT RESPONSE
% % Simulate the Simulink model:
% % Set stop time and the specific output times
% simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% 
% % extract Simulink results after the model is finished running
% tout = simout.tout; % time vector
% sine_tran = simout.in_sink; % input vector
% out_tran = simout.out_sink; % output vector
% 
% % Plot the Simulink transient response:
% figure()
% hold on;
% plot(tout, sine_tran);
% plot(tout, out_tran);
% legend("Input", "Output");
% xlabel('Time (s)');
% ylabel('Signal');
% xlim([0, 1/Fin]);
% title('Simulink Predicted Transient Response');
% hold off;

%% NETLIST GENERATION
% Specify the folder to store the generated netlists:
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";

% Before generating new netlists, clear the old folder.
delete(fullfile(dump, "*.txt"));
delete(fullfile(dump, "*.scs"));
delete(fullfile(dump, "*.sp"));
delete(fullfile(dump, "*.ocn"));

% Automatically generate netlists from the soft cells:
% First, generate the top-level netlist (netlist_top). 
% Make sure to include CMFB for the fully differential OTA.
netlist_top = netlist_top_level_gen(sine1.VDD, sine1.VSS, dump, sine1.PDK);
netlist_sine1 = netlist_soft_cell_gen(sine1, netlist_top, dump);
netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
netlist_integ1 = netlist_soft_cell_gen(integ1, netlist_top, dump);
netlist_out_sink = netlist_soft_cell_gen(out_sink, netlist_top, dump);
netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1, integ1.tf.OutputName{1}, -1, dump);

% Optionally export the generated Spectre hierarchy into SPICE syntax.
[spice_top, spice_netlists] = convert_spectre_netlist_set_to_spice(netlist_top, dump); %#ok<NASGU,ASGLU>

% For the soft cells that have their own netlist files outside of the
% top-level netlist (i.e., all netlists that are not sources or sinks),
% collect them to upload to the linux server.
subckts = {netlist_Gm1; netlist_integ1; netlist_cmfb};

% Generate simulation scripts. We modify/produce new spectre netlists,
% generate ocean scripts to extract the spectre results, and return the
% path to identify the output results.

% First, extract DC operating points (including node capacitances):
[ocn0, net0, data_gm1] = ocn_extract_oppoint("gm", "M1", Gm1, netlist_top, dump);
[ocn1, net1, data_gm2] = ocn_extract_oppoint("gm", "M1", integ1,  netlist_top, dump);
[ocn2, net2, data_Gm1_caps] = ocn_extract_caps(Gm1, netlist_top, dump);
[ocn3, net3, data_integ1_caps] = ocn_extract_caps(integ1, netlist_top, dump);

% Next, extract poles and zeros from the ac model:
[ocn4, net4, data_poles, data_zeros] = ocn_extract_pole_zero(integ1.tf.OutputName{1}, sine1, 1,  netlist_top, dump);

% Find the ac response for Gm1, integ1, and the overall system:
[ocn5, net5, data_Av1_mag, data_Av1_phase] = ocn_plot_gain_mag_phase(Gm1.tf.InputName{1}, Gm1.tf.OutputName{1}, 1,  netlist_top, dump);
[ocn6, net6, data_Av2_mag, data_Av2_phase] = ocn_plot_gain_mag_phase(integ1.tf.InputName{1}, integ1.tf.OutputName{1}, 1,  netlist_top, dump);
[ocn7, net7, data_Avsys_mag, data_Avsys_phase] = ocn_plot_gain_mag_phase(Gm1.tf.InputName{1}, integ1.tf.OutputName{1}, 1,  netlist_top, dump);

% Find the transient response at the input and output:
[ocn8, net8, data_in_tran] = ocn_plot_net_tran_response(t(2) - t(1), Tstop, Gm1.tf.InputName{1}, 1,  netlist_top, dump);
[ocn9, net9, data_out_tran] = ocn_plot_net_tran_response(t(2) - t(1), Tstop, integ1.tf.OutputName{1}, 1,  netlist_top, dump);

% Collect all spectre and OCEAN scripts and generate a tcsh script that
% runs them all at once:
netlist_cell = {net0; net1; net2; net3; net4; net5; net6; net7; net8; net9};
ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn9};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% Upload all of the netlists and scripts to the linux server to run.
% Specify the appropriate server (here, "gamma2") and the specific path
% within that server ("~/analog_automation/netlist").
files_cell = [subckts; unique(string(netlist_cell)); unique(string(ocn_cell)); {myshellscript}];
ssh_upload(files_cell, "gamma2", "~/analog_automation/netlist");

% Pause here. At this point, the scripts should be in linux server. The
% instructions after this point should be run only after the spectre
% scripts have been ran successfully.
% // BREAKPOINT

% Download the spectre results from the server:
try
    % download files from server (requires password-less SSH)
    system("scp gamma2:~/analog_automation/netlist/*.txt " + dump);
catch
    fprintf("Downloading files from SSH failed!\n")
end

%% VIEW SIMULATION RESULTS
clear net* ocn*

% Extract operating points from the spectre simulation:
gm_Gm1 = post_extract_oppoint(fullfile(dump, data_gm1));
gm_integ1 = post_extract_oppoint(fullfile(dump, data_gm2));
[Cin_Gm1, Cout_Gm1, ~] = post_extract_caps(fullfile(dump, data_Gm1_caps));
[Cin_integ1, Cout_integ1, ~] = post_extract_caps(fullfile(dump, data_integ1_caps));

% Extract poles and zeros from the ac model:
[poles_net, zeros_net] = post_extract_pole_zero(fullfile(dump, data_poles), fullfile(dump, data_poles));

% Extract the AC gain of the overall system:
[mag_net, phase_net, s_net] = post_plot_gain_mag_phase(fullfile(dump, data_Avsys_mag), fullfile(dump, data_Avsys_phase), 0);

% Extract the simulation's transient response results:
[in_net, tin_net] = post_plot_tran_response(fullfile(dump, data_in_tran), 0);
[out_net, tout_net] = post_plot_tran_response(fullfile(dump, data_out_tran), 0);

% Extract the DC gain of each stage and use it to predict output impedance
% of each stage:
Gm1_Av = post_extract_DC_gain(fullfile(dump, data_Av1_mag));
Gm1_Rout = Gm1_Av/gm_Gm1;
integ1_Av = post_extract_DC_gain(fullfile(dump, data_Av2_mag));
integ1_Rout = integ1_Av/gm_integ1;

% If the soft cells have back-annotation functions available, back-annotate
% gm, Rout, and input/output capacitances to the soft cell model to improve
% prediction accuracy:
Gm1.backannotate_Gm(gm_Gm1); 
Gm1.backannotate_Rout(Gm1_Rout);
Gm1.backannotate_inherent_Cin(Cin_Gm1);
Gm1.backannotate_inherent_Cout(Cout_Gm1);
integ1.backannotate_Gm(gm_integ1);
integ1.backannotate_Rout(integ1_Rout);
integ1.backannotate_inherent_Cin(Cin_integ1);
integ1.backannotate_inherent_Cout(Cout_integ1);

% Using connect_route, re-evaluate the soft cell ac response:
Hnew = connect_route({Gm1, integ1}, Gm1, 1, integ1, 1);

% PLOTTING COMPARISON: MODEL BACK-ANNOTATION
% Plot the bode response for the system response (H):
figure()
ac = bodeplot(H, Hnew);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
legend("Original", "Back-annotated");
grid on

% Find the bandwidth, GBW, and dcgain from the predicted AC response:
ac_BW_new = bandwidth(Hnew)/2/pi;
ac_GBW_new = getGainCrossover(Hnew, 1)/2/pi;
ac_Av_new = dcgain(Hnew);
fprintf("Predicted AC response (with back-annotation):\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", num2spectre(ac_BW_new), num2spectre(ac_GBW_new), num2spectre(20*log10(ac_Av_new)));

% Plot the pole-zero map of the predicted AC response:
figure()
pzplot(H, Hnew);
legend("Original", "Back-annotated");
grid on

% PLOTTING COMPARISON: MODEL vs. SIMULATION
% Compare the ac response:

% Extract the AC response from the state-space model 'Hnew' first:
[model_mag, model_phase, model_w] = bode(Hnew, s_net.*2.*pi);
slog = log10(s_net);
model_mag = 20.*log10(model_mag);

figure()
title("Back-annotated Model vs. Simulation Results")
hold on
yyaxis left
plot(slog, mag_net);
plot(slog, squeeze(model_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, phase_net);
plot(slog, squeeze(model_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

% % Compare the poles and zeros locations:
% % First, create a zpk model with the same poles/zeros as the simulated
% % response and arbitrary gain to use in pzplot:
% Hnet = zpk(zeros_net, poles_net, 1);
% figure()
% pzplot(Hnew, Hnet);
% legend("Model", "Netlist");
% grid on

% % Compare the transient response:
% % Resimulate the back-annotated model:
% simout = sim(mymodel, 'StopTime', num2str(Tstop), 'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');
% 
% % extract Simulink results after the model is finished running
% tout = simout.tout; % time vector
% sine_tran = simout.in_sink; % input vector
% out_tran = simout.out_sink; % output vector
% 
% % Plot the Simulink transient response:
% figure()
% hold on;
% plot(tout, sine_tran);
% plot(tin_net, in_net);
% plot(tout, out_tran);
% plot(tout_net, out_net);
% legend("Model Input", "Netlist Input", "Model Output", "Netlist Output");
% xlabel('Time (s)');
% ylabel('Signal');
% xlim([0, 1/Fin]);
% title('Back-annotated Model vs. Simulated Transient Response');
% hold off;

% close simulink model
close_system(mymodel, 0);
