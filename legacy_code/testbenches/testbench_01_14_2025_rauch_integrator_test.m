%% 1.14.2025
% Looking at inner loop of Rauch filter. Searching for Q factor error...

clear; clc; 

% set path
cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project'

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project\dump\freePDKswitch\rauch_integ";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% closed loop:
% assign sources and sinks
sine1 = SineSource('sine1', 10e3, 1e-3, 0.9, "voltage", mymodel);
sig_in = IVSink('sig_in', 'voltage', 1, 0, mymodel);
sig_out = IVSink('sig_out', 'voltage', 1, 10e-12, mymodel);

% generate rauch filter
fo = 100e3; G = 1; Q = 0.7; GBW = 10e6;

% calculate op-amp sizing parameters
Cload = sig_out.get_Cin(1);
Av_min = G*10;
Cs_ideal = round(0.5*Cload, 12); % round to pF 
Av = AvClass("Av", -Av_min, GBW, Cs_ideal, 2*Cload, 0, 0, 1, mymodel);
VOCM = Av.VDD/2;
Av.set_VOCM(VOCM);

% op-amp will drive C5 + Cload = 2*Cload
C5 = Cload;
k = 2*pi*fo*C5;
C2 = 4*Q^2*(G + 1)*C5;
R1 = 1/Q/2/G/k;
R3 = 1/Q/2/(G + 1)/k;
R4 = 1/Q/2/k;

% instantiate feedback loops
sum_inner = feedback_route_RC("sum_inner", "+", R3, 0, Inf, C5, 0, 0, Av, 1, Av, 1, {Av}, mymodel);
sum_outer = feedback_route_RC_loaded("sum_outer", "+", R1, 0, R4, 0, Inf, C2, sine1, 1, ...
            Av, 1, sum_inner, 1, {sum_inner, Av}, mymodel);

% finish routing simulink testbench
series_route(sine1, 1, sig_in, 1, mymodel);
series_route(Av, 1, sig_out, 1, mymodel);

% complete tf routing
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, sum_outer.tf.OutputName);

%% netlist automation
% create netlist
netlist_top = netlist_top_level_gen(1.8, 0, dump, Av.PDK);
netlist_sine = netlist_soft_cell_gen(sine1, netlist_top, 1, dump);
netlist_load = netlist_soft_cell_gen(sig_out, netlist_top, 1, dump);
netlist_Av = netlist_soft_cell_gen(Av, netlist_top, 1, dump);
netlist_sum1 = netlist_soft_cell_gen(sum_inner, netlist_top, 1, dump);
netlist_sum2 = netlist_soft_cell_gen(sum_outer, netlist_top, 1, dump);
netlist_cmfb1 = netlist_cmfb_gen(netlist_top, Av, 1, Av.dst_blocks{1}.net, 1, dump);

% specify simulation type
[ocn1, net1, data1_mag, data1_phase] = ocn_plot_gain_mag_phase(sum_outer.src_blocks{1}.net, Av.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn2, net2, data2_mag, data2_phase] = ocn_plot_loopgain_mag_phase(sum_outer, 1, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gm", Av, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase(sum_inner.dst_blocks{1}.net, "Av_vs", 1, netlist_top, dump);
[ocn5, net5, data5] = ocn_extract_caps(Av, netlist_top, dump);
[ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("Av_vs", Av.dst_blocks{1}.net, 1, netlist_top, dump);
[ocn7, net7, data7] = ocn_extract_oppoint("gm_buffer", Av, netlist_top, dump);
[ocn8, net8, data8_mag, data8_phase] = ocn_plot_gain_mag_phase(sum_inner.src_blocks{1}.net, Av.dst_blocks{1}.net, 1, netlist_top, dump);
nets = {net1, net2, net3, net4, net5, net6, net7, net8};
oceans = {ocn1, ocn2, ocn3, ocn4, ocn5, ocn6, ocn7, ocn8};

% produce shellscript
myshellscript = generate_shellscript("myshellscript", nets, oceans, 0, dump);
% close_system(mymodel, 0); return;

clear net* ocn*

%% back-annotation
% extract parameters from spectre simulation
gm_Av = post_extract_oppoint(fullfile(dump, data3));
gain_Av = post_extract_DC_gain(fullfile(dump, data4_mag));
gm_buffer_Av = post_extract_oppoint(fullfile(dump, data7));
gain_Av_buffer = post_extract_DC_gain(fullfile(dump, data6_mag));
Rs_Av = gain_Av/gm_Av;
Rout_Av = gain_Av_buffer/gm_buffer_Av;
[Cin_Av, Cout_Av, Cs_Av] = post_extract_caps(fullfile(dump, data5));

% call back-annotation functions
Av.backannotate_gm_OTA(-gm_Av);
Av.backannotate_Rs(Rs_Av);
Av.backannotate_inherent_Cin(Cin_Av);
Av.backannotate_Cs(Cs_Av);
Av.backannotate_inherent_Cout(Cout_Av);

% reroute transfer function
[H, L] = connect_route_with_openloop({Av, sum_inner, sum_outer}, sum_outer, 1, Av, 1, sum_outer.tf.OutputName);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);
[Lb, La] = ss2tf(L.A, L.B, L.C, L.D);
L_tf = tf(Lb, La);

H_integ = connect_route({Av, sum_inner}, sum_inner, 1, Av, 1);
[H_integb, H_intega] = ss2tf(H_integ.A, H_integ.B, H_integ.C, H_integ.D);
H_integ_tf = tf(H_integb, H_intega);
[integ_mag, integ_phase, integ_s] = post_plot_gain_mag_phase(fullfile(dump, data8_mag), fullfile(dump, data8_phase));

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data1_mag), fullfile(dump, data1_phase));
[loopgain_mag, loopgain_phase, loop_s] = post_plot_gain_mag_phase(fullfile(dump, data2_mag), fullfile(dump, data2_phase));

w = 2.*pi.*s;
slog = log10(s);
loop_w = 2.*pi.*loop_s;
loop_slog = log10(loop_s);

[model_mag, model_phase, ~] = bode(H, w);
model_mag = 20.*log10(model_mag);

[model_mag_loop, model_phase_loop, ~] = bode(L, loop_w);
model_mag_loop = 20.*log10(model_mag_loop);

figure()
title("Netlist vs. Model (Open-Loop)")
hold on
yyaxis left
plot(loop_slog, loopgain_mag);
plot(loop_slog, squeeze(model_mag_loop));
ylim([0 35]); xlim([1 6]);
ylabel("Magnitude (dB)");
yyaxis right
plot(loop_slog, loopgain_phase);
plot(loop_slog, squeeze(model_phase_loop));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

figure()
title("Netlist vs. Model (Closed-Loop)")
hold on
yyaxis left
plot(slog, gain_mag);
plot(slog, squeeze(model_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, gain_phase);
plot(slog, squeeze(model_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% integ plotting
% get inner loop tf
integ_w = 2.*pi.*integ_s;
integ_slog = log10(integ_s);

[model_mag_integ, model_phase_integ, ~] = bode(H_integ, integ_w);
model_mag_integ = 20.*log10(model_mag_integ);

figure()
title("Netlist vs. Model (Integrator)")
hold on
yyaxis left
plot(integ_slog, integ_mag);
plot(integ_slog, squeeze(model_mag_integ));
ylim([0 35]); xlim([1 6]);
ylabel("Magnitude (dB)");
yyaxis right
plot(integ_slog, integ_phase);
plot(integ_slog, squeeze(model_phase_integ));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Netlist Gain', 'Model Gain', 'Netlist Phase', 'Model Phase');
hold off

%% Hinteg vs. OL response
figure()
title("Integrator vs. Open-Loop Response (Model)")
hold on
yyaxis left
plot(integ_slog, squeeze(model_mag_integ));
plot(loop_slog, squeeze(model_mag_loop));
ylabel("Magnitude (dB)");
ylim([0 35]); xlim([1 6]);
yyaxis right
plot(integ_slog, squeeze(model_phase_integ));
plot(loop_slog, squeeze(model_phase_loop));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Integ Gain', 'Loop Gain', 'Integ Phase', 'Loop Phase');
hold off

figure()
title("Integrator vs. Open-Loop Response (Netlist)")
hold on
yyaxis left
plot(integ_slog, integ_mag);
plot(loop_slog, loopgain_mag);
ylabel("Magnitude (dB)");
ylim([0 35]); xlim([1 6]);
yyaxis right
plot(integ_slog, integ_phase);
plot(loop_slog, loopgain_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Integ Gain', 'Loop Gain', 'Integ Phase', 'Loop Phase');
hold off

% close simulink model
close_system(mymodel, 0);