%% 11.13.2025
% Simulating comparator

clear; clc;
cd 'C:\Users\sandr\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'comp_model';
dump = "C:\Users\sandr\OneDrive\Documents\MATLAB\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically

%% simulation parameters
Fs = 10000; % number of samples
fin = 1e7;
amplitude = 0.01;
t_start = 0;
t_stop = 20/fin;
t = linspace(t_start, t_stop, Fs); % time interval
t_step = t(2) - t(1);
netlist_only = 0;

%% comparator specifications
CL = 0.5e-12;
tp_min = 10e-9;
Av_min = 10;

%% create system
% create soft cells
vinp = PulseSource("vinp", fin, 0, amplitude/2, 0.5, 10e-12, 0.9, "voltage", 0, mymodel);
vinm = PulseSource("vinm", fin, 1/fin/2, amplitude/2, 0.5, 10e-12, 0.9, "voltage", 0, mymodel);
% vinp = SineSource("vinp", fin, 0, amplitude/2, 0.9, "voltage", 0, mymodel);
% vinm = SineSource("vinm", fin, 90, -amplitude/2, 0.9, "voltage", 0, mymodel);
vinp_probe = IVSink("vinp_probe", "voltage", 0, 0, 0, mymodel);
vinm_probe = IVSink("vinm_probe", "voltage", 0, 0, 0, mymodel);
vout_probe = IVSink("vout_probe", "voltage", Inf, CL, 0, mymodel);

comp = CompClass("comp", tp_min, Av_min, CL, mymodel);
vout_cross = (comp.VOH + comp.VOL)/2;

% soft cell routing
series_route(vinp, 1, comp, 1, mymodel);
series_route(vinm, 1, comp, 2, mymodel);
series_route(comp, 1, vout_probe, 1, mymodel);
series_route(vinp, 1, vinp_probe, 1, mymodel);
series_route(vinm, 1, vinm_probe, 1, mymodel);

% complete tf routing
H = connect_route({comp}, comp, 1, comp, 1);
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);

%% netlist automation
% generate netlists
netlist_top = netlist_top_level_gen(comp.VDD, comp.VSS, dump, comp.PDK);
netlist_vinp = netlist_soft_cell_gen(vinp, netlist_top, dump);
netlist_vinm = netlist_soft_cell_gen(vinm, netlist_top, dump);
netlist_vout_probe = netlist_soft_cell_gen(vout_probe, netlist_top, dump);

netlist_1 = netlist_soft_cell_gen(comp, netlist_top, dump);
subckts = {netlist_1};

% generate simulations
[ocn0, net0, data0] = ocn_extract_oppoint("gm", "M0", comp, netlist_top, dump);
[ocn1, net1, data1] = ocn_extract_oppoint("gds", "M0", comp, netlist_top, dump);
[ocn2, net2, data2] = ocn_extract_oppoint("gm", "M4", comp, netlist_top, dump);
[ocn3, net3, data3] = ocn_extract_oppoint("gds", "M4", comp, netlist_top, dump);
[ocn4, net4, data4_mag, data4_phase] = ocn_plot_gain_mag_phase_d2s(comp.src_blocks{1}.net, comp.src_blocks{2}.net, comp.dst_blocks{1}.net, netlist_top, dump);
% [ocn5, net5, data5_mag, data5_phase] = ocn_plot_gain_mag_phase_d2s(comp.src_blocks{1}.net, comp.src_blocks{2}.net, "comp_vs", netlist_top, dump);
% [ocn6, net6, data6_mag, data6_phase] = ocn_plot_gain_mag_phase("comp_vs", comp.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn7, net7, data7] = ocn_plot_net_tran_response(t_step, t_stop, comp.src_blocks{1}.net, 0, netlist_top, dump);
[ocn8, net8, data8] = ocn_plot_net_tran_response(t_step, t_stop, comp.src_blocks{2}.net, 0, netlist_top, dump);
% [ocn9, net9, data9] = ocn_plot_net_tran_response(t_step, t_stop, "comp_vs", 0, netlist_top, dump);
[ocn10, net10, data10] = ocn_plot_net_tran_response(t_step, t_stop, comp.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn11, net11, data11] = ocn_plot_node_tran_response(t_step, t_stop, "inst_comp.M4:g", netlist_top, dump);
[ocn12, net12, data12] = ocn_plot_node_tran_response(t_step, t_stop, "inst_comp.vout1", netlist_top, dump);
[ocn13, net13, data13] = ocn_extract_caps(comp, netlist_top, dump);
[ocn14, net14, data14p, data14z] = ocn_extract_pole_zero(comp.dst_blocks{1}.net, vinp, 0, netlist_top, dump);
[ocn15, net15, data15r, data15f] = ocn_extract_crossings(t_step, t_stop, comp.dst_blocks{1}.net, 0, netlist_top, dump);
[ocn16, net16, data16r, data16f] = ocn_extract_crossings_diff(t_step, t_stop, vinp.dst_blocks{1}.net, vinm.dst_blocks{1}.net, netlist_top, dump);

% produce shellscript
% netlist_cell = {net0; net1; net2; net3; net4; net5; net6; net7; net8; net9; net12; net13; net14; net15; net16};
% ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn5; ocn6; ocn7; ocn8; ocn9; ocn12; ocn13; ocn14; ocn15; ocn16};
netlist_cell = {net0; net1; net2; net3; net4; net7; net8; net12; net13; net14; net15; net16};
ocn_cell = {ocn0; ocn1; ocn2; ocn3; ocn4; ocn7; ocn8; ocn12; ocn13; ocn14; ocn15; ocn16};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, "", dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
if netlist_only
    files_cell = [subckts; unique(string(netlist_cell)); unique(string(ocn_cell)); {myshellscript}];
    ssh_upload(files_cell, "gamma2", "~/analog_automation/netlist");
    close_system(mymodel, 0); 
    return; 
end

try
    % download files from server (requires password-less SSH)
    system("scp gamma2:~/analog_automation/netlist/*.txt " + dump);
catch
    fprintf("Downloading files from SSH failed!\n")
end

%% plotting comparison
[net_mag, net_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data4_mag), fullfile(dump, data4_phase), 0);
[vinp_tran, ~] = post_plot_tran_response(fullfile(dump, data7), 0);
[vinm_tran, ~] = post_plot_tran_response(fullfile(dump, data8), 0);
[vout_tran, tsim] = post_plot_tran_response(fullfile(dump, data10), 0);
[iout_tran, ~] = post_plot_tran_response(fullfile(dump, data12), 0);

% compare propagation times
[tpp, tpm] = post_extract_tp(fullfile(dump, data16r), fullfile(dump, data16f), fullfile(dump, data15r), fullfile(dump, data15f));
tpp_avg = mean(tpp(2:end));
tpm_avg = mean(tpm);
if length(tpm) > length(tpp)
    tpp = vertcat(0, tpp);
end
n = length(tpp) + length(tpm);
tpp_wave = [tpp tpm].';
tpp_wave = tpp_wave(:).';
tpp_time = (1/fin/2).*linspace(0, length(tpp_wave) - 1, length(tpp_wave));

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);

%% back-annotation
% % extract simulation parameters
% [Cin, Cout, Cs] = post_extract_caps(fullfile(dump, data13));
% gm1 = post_extract_oppoint(fullfile(dump, data0));
% gm2 = post_extract_oppoint(fullfile(dump, data2));
% gain = post_extract_DC_gain(fullfile(dump, data4_mag));
% rout = gain/gm1/comp.chart.B;
% 
% % back-annotate soft cells
% comp.backannotate_Gm1(gm1);
% comp.backannotate_Gm2(gm2);
% % comp.backannotate_Rs(1/gm2);
% comp.backannotate_Rout(rout);
% comp.backannotate_inherent_Cin(Cin, 1);
% comp.backannotate_inherent_Cin(Cin, 2);
% comp.backannotate_inherent_Cout(Cout);
% comp.backannotate_Cs(Cs);

[poles_array, zeros_array] = post_extract_pole_zero(fullfile(dump, data14p), fullfile(dump, data14z));
comp.set_fs(poles_array(1));
comp.set_fout(poles_array(2));

% re-evaluate bode function
Hold = H;
H = connect_route({comp}, comp, 1, comp, 1);
[model_mag, model_phase, ~] = bode(H, w);
model_mag = 20.*log10(model_mag);
[old_model_mag, old_model_phase, ~] = bode(Hold, w);
old_model_mag = 20.*log10(old_model_mag);

%% rerun simulink simulation
% comp.set_adj(1);
out1 = sim(mymodel, 'StopTime', num2str(t_stop) ,'OutputOption', 'SpecifiedOutputTimes', 'OutputTimes', 't');

% plot figure
figure()
title("Frequency Response: Before and After Back-Annotation")
hold on
yyaxis left
plot(slog, squeeze(old_model_mag));
plot(slog, squeeze(model_mag));
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(old_model_phase));
plot(slog, squeeze(model_phase));
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Original Gain', 'New Gain', 'Original Phase', 'New Phase');
hold off

% plot figure
figure()
title("Frequency Response: Netlist vs. Model")
hold on
yyaxis left
plot(slog, squeeze(model_mag));
plot(slog, net_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(model_phase));
plot(slog, net_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

figure()
subplot(2, 1, 1);
title("Transient Response")
hold on
plot(tsim, iout_tran);
ylabel("Iout (A)");
xlabel("Time (s)");
xlim([4/fin 6/fin]);
legend('Iout');
hold off
subplot(2, 1, 2);
hold on
yyaxis left
plot(tsim, vinp_tran - vinm_tran);
ylabel("Vin (V)");
yyaxis right
plot(tsim, vout_tran);
xlim([4/fin 6/fin]);
ylabel("Vout (V)");
xlabel("Time (s)");
legend('Vin', 'Vout')
hold off

figure()
title("Transient Response")
hold on
yyaxis left
plot(out1.tout, out1.vinp_probe - out1.vinm_probe);
plot(tsim, vinp_tran - vinm_tran);
ylabel("Vin (V)");
yyaxis right
plot(out1.tout, out1.vout_probe);
plot(tsim, vout_tran);
yline(vout_cross);
xlim([4/fin 6/fin]);
ylabel("Vout (V)");
xlabel("Time (s)");
legend('Vid (Model)', 'Vid (Netlist)', 'Vout (Model)', 'Vout (Netlist)', 'Vout Crossing');
hold off
% figure()
% title("Transient Response")
% hold on
% plot(out1.tout, out1.vinp_probe - out1.vinm_probe);
% plot(tsim, vinp_tran - vinm_tran);
% plot(out1.tout, out1.vout_probe);
% plot(tsim, vout_tran);
% yline(vout_cross);
% xlim([5/fin 6/fin]);
% ylabel("Signal (V)");
% xlabel("Time (s)");
% legend('Vid (Model)', 'Vid (Netlist)', 'Vout (Model)', 'Vout (Netlist)', 'Vout Crossing');
% hold off

figure()
title("Propagation Delay vs. Time")
hold on
plot(out1.tout, out1.comp_tp);
% yline(tpp_avg, 'r', 'LineStyle', '--', 'LineWidth', 2);
% yline(tpm_avg, 'g', 'LineStyle', '--', 'LineWidth', 2);
scatter(tpp_time, tpp_wave, 100, 'x', 'LineWidth', 2);
% yline(1/fin, 'LineWidth', 2);
xlim([3/fin 8/fin]);
ylabel("Propagation Delay (s)");
xlabel("Simulation Time (s)");
legend('tp (Model)', 'tp (Netlist)'); %, 'Period');
hold off

figure()
title("Propagation Delay vs. Time")
hold on
plot(out1.tout, out1.comp_tp);
% yline(tpp_avg, 'r', 'LineStyle', '--', 'LineWidth', 2);
% yline(tpm_avg, 'g', 'LineStyle', '--', 'LineWidth', 2);
scatter(tpp_time, tpp_wave, 100, 'x', 'LineWidth', 2);
yline(1/fin, 'LineWidth', 2);
xlim([3/fin 8/fin]);
ylabel("Propagation Delay (s)");
xlabel("Simulation Time (s)");
legend('tp (Model)', 'tp (Netlist)', 'Period');
hold off

% plot figure
figure()
title("Transient Response: Model")
hold on
yyaxis left
plot(out1.tout, out1.vinp_probe - out1.vinm_probe);
plot(out1.tout, out1.vout_probe, 'g', 'LineStyle', '-');
ylabel("Voltage (V)");
yyaxis right
plot(out1.tout, out1.comp_tp);
ylabel("Propagation Delay (s)");
xlabel("Time (s))");
xlim([4/fin 7/fin]);
legend('V_{in}', 'V_{out}', 't_p');
hold off

%% close simulink model
close_system(mymodel, 0);