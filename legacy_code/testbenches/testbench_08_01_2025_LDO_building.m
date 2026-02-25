%% 08.01.2025
% LDO trial design

clear; clc; 

cd 'C:\Users\andre\OneDrive\Documents\MATLAB\analog_automation_project';

% add function/class library
addpath(genpath('analog_auto_functions'));
% add soft cells Simulink library
addpath('analog_soft_cell_library');

%% initialize testbench
mymodel = 'temp_workspace';
dump = "C:\Users\andre\OneDrive\Documents\MATLAB\dump";
open_system(new_system(mymodel)); % create new simulink file programmatically
size_Gm = 0;
netlist_only = 0;

%% create system
if size_Gm
    Gm1 = GmClass("Gm1", 500e-6, 23.75, 0, 30e-15, 1, mymodel);
    sig_in = SineSource("sig_in", 0, 1e-3, 1.2, "voltage", 1, mymodel);
    sig_out = IVSink("sig_out", "current", 30e-15, 1, mymodel);
    sig_out.set_VICM(Gm1.VDD/2);
    series_route(sig_in, 1, Gm1, 1, mymodel);
    series_route(Gm1, 1, sig_out, 1, mymodel);
    H = connect_route({Gm1, sig_out}, Gm1, 1, sig_out, 1);
else
    buffer = AvClass("buffer", 1, 370e6, 0, 800e-15, "P", 0, 0, 0, mymodel);
    sig_in = SineSource("sig_in", 0, 1e-3, buffer.VDD/2, "voltage", 0, mymodel);
    sig_out = IVSink("sig_out", "voltage", 800e-15, 0, mymodel);
    series_route(sig_in, 1, buffer, 1, mymodel);
    series_route(buffer, 1, sig_out, 1, mymodel);
    H = connect_route({buffer, sig_out}, buffer, 1, sig_out, 1);
end

%% bode plot of frequency response
% figure()
% h = bodeplot(H, {(10*2*pi), ((10e9)*2*pi)});
% setoptions(h, 'FreqUnits', 'Hz');

%% netlist automation
if size_Gm
    netlist_top = netlist_top_level_gen(Gm1.VDD, Gm1.VSS, dump, Gm1.PDK);
    netlist_Gm1 = netlist_soft_cell_gen(Gm1, netlist_top, dump);
    netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
    netlist_sig_in = netlist_soft_cell_gen(sig_in, netlist_top, dump);
    netlist_cmfb = netlist_cmfb_gen(netlist_top, Gm1, Gm1.dst_blocks{1}.net, 1, dump);
    
    [ocn0, net0, data0_mag, data0_phase] = ocn_plot_gain_mag_phase(Gm1.src_blocks{1}.net, Gm1.dst_blocks{1}.net, 1, netlist_top, dump);
    [ocn1, net1, data1] = ocn_extract_caps(Gm1, netlist_top, dump);
    [ocn2, net2, data2] = ocn_extract_oppoint("gm", Gm1, netlist_top, dump);
else
    netlist_top = netlist_top_level_gen(buffer.VDD, buffer.VSS, dump, buffer.PDK);
    netlist_sig_out = netlist_soft_cell_gen(sig_out, netlist_top, dump);
    netlist_buffer = netlist_soft_cell_gen(buffer, netlist_top, dump);
    netlist_sig_in = netlist_soft_cell_gen(sig_in, netlist_top, dump);
    
    [ocn0, net0, data0_mag, data0_phase] = ocn_plot_gain_mag_phase(buffer.src_blocks{1}.net, buffer.dst_blocks{1}.net, 0, netlist_top, dump);
    [ocn1, net1, data1] = ocn_extract_caps(buffer, netlist_top, dump);
    [ocn2, net2, data2] = ocn_extract_oppoint("gm", buffer, netlist_top, dump);
end

% produce shellscript
netlist_cell = {net0; net1; net2};
ocn_cell = {ocn0; ocn1; ocn2};
myshellscript = generate_shellscript("myshellscript", netlist_cell, ocn_cell, 0, dump);

% run shellscript
% system('dos2unix myshellscript.tcsh');
% system('tcsh myshellscript.tcsh');
% move onto data processing...
if netlist_only
    close_system(mymodel, 0); return; 
end

%% plotting comparison
[gain_mag, gain_phase, s] = post_plot_gain_mag_phase(fullfile(dump, data0_mag), fullfile(dump, data0_phase));

% extract plotting arrays
w = 2.*pi.*s;
slog = log10(s);

%% post-simulation extraction
[Cin, Cout, ~] = post_extract_caps(fullfile(dump, data1));
gm = post_extract_oppoint(fullfile(dump, data2));
gain = post_extract_DC_gain(fullfile(dump, data0_mag));
Rout = gain/gm;

%% back-annotation
if size_Gm
    Gm1.backannotate_Gm(gm);
    Gm1.backannotate_Rout(Rout);
    Gm1.backannotate_inherent_Cin(Cin);
    Gm1.backannotate_inherent_Cout(Cout);
    H = connect_route({Gm1, sig_out}, Gm1, 1, sig_out, 1);
else
    buffer.backannotate_gm_buffer(gm);
    buffer.backannotate_Rout(Rout);
    buffer.backannotate_inherent_Cin(Cin);
    buffer.backannotate_inherent_Cout(Cout);
    H = connect_route({buffer, sig_out}, buffer, 1, sig_out, 1);
end

% re-evaluate bode function
[Hb, Ha] = ss2tf(H.A, H.B, H.C, H.D);
H_tf = tf(Hb, Ha);

% get phase margin
[~, PM, ~, omega_pm] = margin(H_tf);
fprintf('DC is %0.1f V/V. Bandwidth is %sHz.\n', dcgain(H_tf), num2spectre(bandwidth(H_tf)/2/pi));
fprintf('Phase margin is %0.1f degrees at frequency %sHz.\n', 180 + PM, num2spectre(omega_pm/2/pi));

[sim_mag, sim_phase, ~] = bode(H, w);
sim_mag = 20.*log10(sim_mag);

% plot figure
figure()
title("Netlist vs. Model")
hold on
yyaxis left
plot(slog, squeeze(sim_mag));
plot(slog, gain_mag);
ylabel("Magnitude (dB)");
yyaxis right
plot(slog, squeeze(sim_phase));
plot(slog, gain_phase);
ylabel("Phase (deg)");
xlabel("Log Frequency (Hz)");
legend('Model Gain', 'Netlist Gain', 'Model Phase', 'Netlist Phase');
hold off

%% close simulink model
close_system(mymodel, 0);
