%% Sample script for analog filters
% % 4/22/2026
% This script uses the soft cell model to build and simulate analog filters. 
% This script will generate both a low-pass Rauch and Tow-Thomas filter 
% the given input specifications, and then compare them. The soft cell
% model simulates frequency response by having each soft cell contain a tf
% object property that defines that soft cell's transfer function, and
% each soft cell corresponds with a Simulink block that can be used to
% predict the time-domain response.

% This script walks through building the filters with the soft cell model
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
Fin = 50e3; % input frequency (Hz)
VCM = 0.9; % common-mode input level (V)
CL = 10e-12; % expected output load (F)
Tstop = 5/Fin; % simulation stop time
N = 2000; % number of simulation steps
t = linspace(0, Tstop, N); % simulation time steps

% Filter specifications:
fo = 50e3; % LPF bandwidth
G = 1; % target DC gain at fo
Q = 0.7; % target Q-factor of the active filter
GBW = 10e6; % gain-bandwidth product target for the op-amp(s) used

% Initialize soft cell parameters
% The following parameters are used to perform initial sizing.
% These parameters constrain the performance each soft cell can achieve by
% making them obey realistic design trade-offs:

% LOW-PASS RAUCH FILTER:
% Let op-amp drive C5 + CL = 2*CL
C5r = CL;
k = 2*pi*fo*C5r;
C2r = 4*Q^2*(G + 1)*C5r;
R1r = 1/Q/2/G/k;
R3r = 1/Q/2/(G + 1)/k;
R4r = 1/Q/2/k;

% round RC's to resonable sig figs
R1r = round(R1r, -2);
R3r = round(R3r, -2);
R4r = round(R4r, -2);
C2r = round(C2r*0.95, 12); % round to pF
Csr = round(0.5*CL, 12); % round to pF 

% LOW-PASS TOW-THOMAS FILTER:
ideal_R = 10e3; % arbitrary specifications
R4t = ideal_R;
R1t = G*R4t;
R2t = R1t/Q;
C1t = 1/R2t/(2*pi*fo);

% round RC's to resonable sig figs
R2t = round(R2t, -2);
C1t = round(C1t*0.95, 12); % round to pF
Cst = round(0.25*C1t, 12); % round to pF

% SHARED PARAMETERS:
Av_min = G*10; 

%% CREATE SOFT CELL MODEL
% Initalize Simulink model file:
mymodel = "filter_sample_design"; % name for Simulink model file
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

% Input sinusoidal sources
sine1 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);

% Probes to look at transients in Simulink. These probes also simulate
% output loading. 
in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, mymodel);
out1_sink = IVSink("out1_sink", "voltage", Inf, CL, 1, mymodel);
out2_sink = IVSink("out2_sink", "voltage", Inf, CL, 1, mymodel);
out3_sink = IVSink("out3_sink", "voltage", Inf, CL, 1, mymodel);

% Rauch filter: wrap two nested feedback loops around an op-amp:
Av0 = ActiveAvClass("Av0", -Av_min, GBW, Csr, CL + C5r, "N", 1, mymodel);
Av0.set_VOCM(VCM); % imitate CMFB
sum_inner = RCnetSumFBClass("sum_inner", {"+", "+"}, [R3r Inf], [0 C5r], Inf, 0, "voltage", 1, mymodel);
sum_outer = RCnetSumFBClass("sum_outer", {"+", "+"}, [R1r R4r], [0 0], Inf, C2r, "voltage", 1, mymodel);

% Rauch filter (2nd implementation): one feedback loop + one integrator
integ = integVVClass("integ", -1/(R3r*C5r), C5r, -Av_min, GBW, Csr, CL, 1, mymodel);
sum_integ = RCnetSumFBClass("sum_integ", {"+", "+"}, [R1r R4r], [0 0], Inf, C2r, "voltage", 1, mymodel);
integ.set_VOCM(VCM); % imitate CMFB

% Tow-Thomas (TT) biquad filter: two op-amps and two feedback loops
Av1 = ActiveAvClass("Av1", -Av_min, GBW, Cst, C1t, "N", 1, mymodel); 
Av2 = ActiveAvClass("Av2", -Av_min, GBW, Cst, C1t + CL, "N", 1, mymodel); 
Av1.set_VOCM(VCM); % imitate CMFB
Av2.set_VOCM(VCM); % imitate CMFB
sum1 = RCnetNSumClass("sum1", {"+", "+", "-"}, [R4t R1t R2t], [0 C1t 0], "voltage", 1, mymodel);
sum2 = RCnetSumFBClass("sum2", {"+", "+"}, [R2t Inf], [0 C1t], Inf, 0, "voltage", 1, mymodel);

% Route the soft cells together:
% Rauch filter routing:
series_route(sine1, 1, in_sink, 1, mymodel);
series_route(sine1, 1, sum_outer, 1, mymodel);
series_route(Av0, 1, sum_outer, 2, mymodel);
series_route(sum_outer, 1, sum_inner, 1, mymodel);
series_route(Av0, 1, sum_inner, 2, mymodel);
series_route(sum_inner, 1, Av0, 1, mymodel);
series_route(Av0, 1, out1_sink, 1, mymodel);

% Rauch filter (integrator implementation) routing:
series_route(sine1, 1, sum_integ, 1, mymodel);
series_route(integ, 1, sum_integ, 2, mymodel);
series_route(sum_integ, 1, integ, 1, mymodel);
series_route(integ, 1, out2_sink, 1, mymodel);

% TT Biquad filter routing:
series_route(sine1, 1, sum1, 1, mymodel);
series_route(Av1, 1, sum1, 2, mymodel);
series_route(sum1, 1, Av1, 1, mymodel);
series_route(Av1, 1, sum2, 1, mymodel);
series_route(Av2, 1, sum2, 2, mymodel);
series_route(Av2, 1, sum1, 3, mymodel);
series_route(sum2, 1, Av2, 1, mymodel);
series_route(Av2, 1, out3_sink, 1, mymodel);

% Complete routing with connect, checking that common-mode voltage levels
% are predicted to match at each port. There's no need to include the input
% source or the probes here. We can also specify the input and output ports
% to calculate the AC response.
Hr = connect_route({Av0, sum_inner, sum_outer}, sum_outer, 1, Av0, 1);
Hi = connect_route({integ, sum_integ}, sum_integ, 1, integ, 1);
Ht = connect_route({Av1, Av2, sum1, sum2}, sum1, 1, Av2, 1);

% Plot the bode response for the system response (H):
figure()
hold on
ac = bodeplot(Hr, Hi, Ht);
legend("Rauch", "Rauch (Integ)", "TT Biquad");
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
grid on
hold off

% Find the bandwidth, GBW, and dcgain from the predicted AC response:
ac_BW_r = bandwidth(Hr)/2/pi;
ac_GBW_r = getGainCrossover(Hr, 1)/2/pi;
ac_Av_r = dcgain(Hr);
ac_BW_ri = bandwidth(Hi)/2/pi;
ac_GBW_ri = getGainCrossover(Hi, 1)/2/pi;
ac_Av_ri = dcgain(Hi);
ac_BW_tt = bandwidth(Ht)/2/pi;
ac_GBW_tt = getGainCrossover(Ht, 1)/2/pi;
ac_Av_tt = dcgain(Ht);
fprintf("Predicted Rauch AC response:\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", num2spectre(ac_BW_r), num2spectre(ac_GBW_r), num2spectre(20*log10(ac_Av_r)));
fprintf("Predicted Rauch (Integ) AC response:\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", num2spectre(ac_BW_ri), num2spectre(ac_GBW_ri), num2spectre(20*log10(ac_Av_ri)));
fprintf("Predicted TT Biquad AC response:\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", num2spectre(ac_BW_tt), num2spectre(ac_GBW_tt), num2spectre(20*log10(ac_Av_tt)));

% Plot the pole-zero map of the predicted AC response:
figure()
hold on
pzplot(Hr, Hi, Ht);
legend("Rauch", "Rauch (Integ)", "TT Biquad");
grid on
hold off

%% SIMULATE TRANSIENT RESPONSE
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
delete(fullfile(dump, "*.ocn"));

% Automatically generate netlists from the soft cells:
% First, generate the top-level netlist (netlist_top). 
% Make sure to include CMFB circuits as well.
netlist_top = netlist_top_level_gen(sine1.VDD, sine1.VSS, dump, sine1.PDK);
netlist_sine1 = netlist_soft_cell_gen(sine1, netlist_top, dump);

% RAUCH NETLIST: (only netlist one implementation)
netlist_Av0 = netlist_soft_cell_gen(Av0, netlist_top, dump);
netlist_sum_inner = netlist_soft_cell_gen(sum_inner, netlist_top, dump);
netlist_sum_outer = netlist_soft_cell_gen(sum_outer, netlist_top, dump);
netlist_cmfb0 = netlist_cmfb_gen(netlist_top, Av0, Av0.dst_blocks{1}.net, 1, dump);
netlist_out1 = netlist_soft_cell_gen(out1_sink, netlist_top, dump);

% TT BIQUAD NETLIST: 
netlist_Av1 = netlist_soft_cell_gen(Av1, netlist_top, dump);
netlist_Av2 = netlist_soft_cell_gen(Av2, netlist_top, dump);
netlist_sum1 = netlist_soft_cell_gen(sum1, netlist_top, dump);
netlist_sum2 = netlist_soft_cell_gen(sum2, netlist_top, dump);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av1, Av1.dst_blocks{1}.net, 1, dump);
netlist_cmfb2 = netlist_cmfb_gen(netlist_top, Av2, Av2.dst_blocks{1}.net, 1, dump);
netlist_out3 = netlist_soft_cell_gen(out3_sink, netlist_top, dump);

% For the soft cells that have their own netlist files outside of the
% top-level netlist (i.e., all netlists that are not sources or sinks),
% collect them to upload to the linux server.
subckts = {netlist_Av0; netlist_sum_inner; netlist_sum_outer; netlist_cmfb0; ...
    netlist_Av1; netlist_Av2; netlist_sum1; netlist_sum2; netlist_cmfb1; netlist_cmfb2};

% Generate simulation scripts. We modify/produce new spectre netlists,
% generate ocean scripts to extract the spectre results, and return the
% path to identify the output results.

% NOTE: For this filter example, we do not extract operating points for
% back-annotation since we need the DC gain of Av0, Av1, and Av2 to
% successfully use Gm to predict Rout, but since Av0, Av1, and Av2 are in
% feedback loops, their ac gains may not be accurate.

% First, extract DC operating points (including node capacitances):
[ocn0, net0, data_gm0] = ocn_extract_oppoint("gm", "M1", Av0, netlist_top, dump);
[ocn1, net1, data_gm1] = ocn_extract_oppoint("gm", "M1", Av1, netlist_top, dump);
[ocn2, net2, data_gm2] = ocn_extract_oppoint("gm", "M1", Av2, netlist_top, dump);
[ocn0b, net0b, data_gm0b] = ocn_extract_oppoint("gm", "B0", Av0, netlist_top, dump);
[ocn1b, net1b, data_gm1b] = ocn_extract_oppoint("gm", "B0", Av1, netlist_top, dump);
[ocn2b, net2b, data_gm2b] = ocn_extract_oppoint("gm", "B0", Av2, netlist_top, dump);
[ocn3, net3, data_caps0] = ocn_extract_caps(Av0, netlist_top, dump);
[ocn4, net4, data_caps1] = ocn_extract_caps(Av1, netlist_top, dump);
[ocn5, net5, data_caps2] = ocn_extract_caps(Av2, netlist_top, dump);

% Next, extract poles and zeros from the ac model:
[ocn6, net6, data_poles_r, data_zeros_r] = ocn_extract_pole_zero(Av0.tf.OutputName{1}, sine1, 1, netlist_top, dump);
[ocn7, net7, data_poles_t, data_zeros_t] = ocn_extract_pole_zero(Av2.tf.OutputName{1}, sine1, 1, netlist_top, dump);

% Find the ac response:
[ocn8, net8, data_Av0_mag, data_Av0_phase] = ocn_plot_gain_mag_phase(Av0.tf.InputName{1}, "Av0_vs", 1, netlist_top, dump);
[ocn9, net9, data_Av1_mag, data_Av1_phase] = ocn_plot_gain_mag_phase(Av1.tf.InputName{1}, "Av1_vs", 1, netlist_top, dump);
[ocn10, net10, data_Av2_mag, data_Av2_phase] = ocn_plot_gain_mag_phase(Av2.tf.InputName{1}, "Av2_vs", 1, netlist_top, dump);
[ocn8b, net8b, data_Av0b_mag, data_Av0b_phase] = ocn_plot_gain_mag_phase("Av0_vs", Av0.tf.OutputName{1},  1, netlist_top, dump);
[ocn9b, net9b, data_Av1b_mag, data_Av1b_phase] = ocn_plot_gain_mag_phase("Av1_vs", Av1.tf.OutputName{1}, 1, netlist_top, dump);
[ocn10b, net10b, data_Av2b_mag, data_Av2b_phase] = ocn_plot_gain_mag_phase("Av2_vs", Av2.tf.OutputName{1}, 1, netlist_top, dump);
[ocn11, net11, data_rauch_mag, data_rauch_phase] = ocn_plot_gain_mag_phase(sine1.tf.OutputName{1}, Av0.tf.OutputName{1}, 1, netlist_top, dump);
[ocn12, net12, data_biquad_mag, data_biquad_phase] = ocn_plot_gain_mag_phase(sine1.tf.OutputName{1}, Av2.tf.OutputName{1}, 1, netlist_top, dump);

% Collect all spectre and OCEAN scripts and generate a tcsh script that
% runs them all at once:
netlist_cell = {net0; net0b; net1; net1b; net2; net2b; net3; net4; net5; net6; net7; net8; net8b; net9b; net10b; net9; net10; net11; net12};
ocn_cell = {ocn0; ocn0b; ocn1; ocn1b; ocn2; ocn2b; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn8b; ocn9; ocn9b; ocn10; ocn10b; ocn11; ocn12};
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
gm0 = post_extract_oppoint(fullfile(dump, data_gm0));
gm1 = post_extract_oppoint(fullfile(dump, data_gm1));
gm2 = post_extract_oppoint(fullfile(dump, data_gm2));
gm0b = post_extract_oppoint(fullfile(dump, data_gm0b));
gm1b = post_extract_oppoint(fullfile(dump, data_gm1b));
gm2b = post_extract_oppoint(fullfile(dump, data_gm2b));
[cin0, cout0, cs0] = post_extract_caps(fullfile(dump, data_caps0));
[cin1, cout1, cs1] = post_extract_caps(fullfile(dump, data_caps1));
[cin2, cout2, cs2] = post_extract_caps(fullfile(dump, data_caps2));

% Extract poles and zeros from the ac model:
[poles_r, zeros_r] = post_extract_pole_zero(fullfile(dump, data_poles_r), fullfile(dump, data_zeros_r));
[poles_t, zeros_t] = post_extract_pole_zero(fullfile(dump, data_poles_t), fullfile(dump, data_zeros_t));

% Extract the AC gain of the overall system:
[mag_net_r, phase_net_r, s_net_r] = post_plot_gain_mag_phase(fullfile(dump, data_rauch_mag), fullfile(dump, data_rauch_phase), 0);
[mag_net_t, phase_net_t, s_net_t] = post_plot_gain_mag_phase(fullfile(dump, data_biquad_mag), fullfile(dump, data_biquad_phase), 0);

% Extract the DC gain of each stage and use it to predict output impedance
% of each stage:
Av0_net = post_extract_DC_gain(fullfile(dump, data_Av0_mag));
Av1_net = post_extract_DC_gain(fullfile(dump, data_Av1_mag));
Av2_net = post_extract_DC_gain(fullfile(dump, data_Av2_mag));
Rs0 = Av0_net/gm0;
Rs1 = Av1_net/gm1;
Rs2 = Av2_net/gm2;
Av0b_net = post_extract_DC_gain(fullfile(dump, data_Av0b_mag));
Av1b_net = post_extract_DC_gain(fullfile(dump, data_Av1b_mag));
Av2b_net = post_extract_DC_gain(fullfile(dump, data_Av2b_mag));
Rout0 = Av0b_net/gm0b;
Rout1 = Av1b_net/gm1b;
Rout2 = Av2b_net/gm2b;

% If the soft cells have back-annotation functions available, back-annotate
% gm, Rout, and input/output capacitances to the soft cell model to improve
% prediction accuracy:
Av0.backannotate_gm_OTA(-gm0);
Av0.backannotate_Rs(Rs0);
Av0.backannotate_gm_buffer(gm0b);
Av0.backannotate_Rout(Rout0);
Av0.backannotate_inherent_Cin(cin0);
Av0.backannotate_inherent_Cout(cout0);
Av0.backannotate_Cs(cs0);
Av1.backannotate_gm_OTA(-gm1);
Av0.backannotate_gm_buffer(gm1b);
Av0.backannotate_Rout(Rout1);
Av1.backannotate_Rs(Rs1);
Av1.backannotate_inherent_Cin(cin1);
Av1.backannotate_inherent_Cout(cout1);
Av1.backannotate_Cs(cs1);
Av2.backannotate_gm_OTA(-gm2);
Av0.backannotate_gm_buffer(gm2b);
Av0.backannotate_Rout(Rout2);
Av2.backannotate_Rs(Rs2);
Av2.backannotate_inherent_Cin(cin2);
Av2.backannotate_inherent_Cout(cout2);
Av2.backannotate_Cs(cs2);

% re-evaluate AC response of the back-annotated model:
Hr2 = connect_route({Av0, sum_inner, sum_outer}, sum_outer, 1, Av0, 1);
Ht2 = connect_route({Av1, Av2, sum1, sum2}, sum1, 1, Av2, 1);

% PLOTTING COMPARISON: MODEL BACK-ANNOTATION
% Plot the bode response for the system response (H):
figure()
hold on
ac = bodeplot(Hr, Hr2);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
legend("Original", "Back-annotated");
title('Bode Response Comparison (Rauch Filter)')
grid on
hold off

figure()
hold on
ac = bodeplot(Ht, Ht2);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
legend("Original", "Back-annotated");
title('Bode Response Comparison (Tow-Thomas Biquad Filter)')
grid on
hold off

% Find the bandwidth, GBW, and dcgain from the predicted AC response:
ac_BW_r2 = bandwidth(Hr2)/2/pi;
ac_GBW_r2 = getGainCrossover(Hr2, 1)/2/pi;
ac_Av_r2 = dcgain(Hr);
ac_BW_tt2 = bandwidth(Ht2)/2/pi;
ac_GBW_tt2 = getGainCrossover(Ht2, 1)/2/pi;
ac_Av_tt2 = dcgain(Ht2);
fprintf("Predicted Rauch AC response (with back-annotation):\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", ...
    num2spectre(ac_BW_r2), num2spectre(ac_GBW_r2), num2spectre(20*log10(ac_Av_r2)));
fprintf("Predicted TT Biquad AC response (with back-annotation):\nBandwidth = %sHz\nGBW = %sHz\nDC Gain = %sdB\n\n", ...
    num2spectre(ac_BW_tt2), num2spectre(ac_GBW_tt2), num2spectre(20*log10(ac_Av_tt2)));

% Plot the pole-zero map of the predicted AC response:
figure()
hold on
pzplot(Hr, Hr2);
legend("Original", "Back-annotated");
grid on
title('Pole-Zero Plot Comparison (Rauch Filter)')
hold off

figure()
hold on
pzplot(Ht, Ht2);
legend("Original", "Back-annotated");
grid on
title('Pole-Zero Plot Comparison (Tow-Thomas Biquad Filter)')
hold off

% PLOTTING COMPARISON: MODEL vs. SIMULATION
% Compare the ac response:

% Extract the AC response from the state-space model 'Hnew' first:
[model_mag_r, model_phase_r, model_w_r] = bode(Hr2, s_net_r.*2.*pi);
slog_r = log10(s_net_r);
model_mag_r = 20.*log10(model_mag_r);

[model_mag_t, model_phase_t, model_w_t] = bode(Ht2, s_net_t.*2.*pi);
slog_t = log10(s_net_t);
model_mag_t = 20.*log10(model_mag_t);

figure()
title("Back-annotated Model vs. Simulation Results (Rauch)")
hold on
yyaxis left
plot(slog_r, mag_net_r);
plot(slog_r, squeeze(model_mag_r));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog_r, phase_net_r);
plot(slog_r, squeeze(model_phase_r));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Back-annotated Model vs. Simulation Results (TT Biquad)")
hold on
yyaxis left
plot(slog_t, mag_net_t);
plot(slog_t, squeeze(model_mag_t));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog_t, phase_net_t);
plot(slog_t, squeeze(model_phase_t));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

% Compare the poles and zeros locations:
% First, create a zpk model with the same poles/zeros as the simulated
% response and arbitrary gain to use in pzplot. Remove any poles/zeros over
% a certain limit
pz_limit = 1e9;
poles_r(abs(poles_r) > pz_limit) = [];
zeros_r(abs(zeros_r) > pz_limit) = [];
poles_t(abs(poles_t) > pz_limit) = [];
zeros_t(abs(zeros_t) > pz_limit) = [];

Hnet_r = zpk(zeros_r, poles_r, 1);
figure()
hold on
pzplot(Hr2, Hnet_r);
legend("Model", "Netlist");
title('Pole-Zero Comparison (Rauch Filter)')
grid on

Hnet_t = zpk(zeros_t, poles_t, 1);
figure()
hold on
pzplot(Ht2, Hnet_t);
legend("Model", "Netlist");
title('Pole-Zero Comparison (Tow-Thomas Biquad Filter)')
grid on

% close simulink model
close_system(mymodel, 0);
