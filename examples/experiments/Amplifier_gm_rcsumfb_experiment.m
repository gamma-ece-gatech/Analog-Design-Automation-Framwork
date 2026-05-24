%% Behavioral experiment: Gm1 followed by Gm2 wrapped in RCnetSumFBClass
% This script builds a behavioral-only model that reuses the effective gm1,
% gm2, and Miller capacitance targets from the canonical two-stage OTA
% example. The first stage is a GmClass, while the second stage is an
% ActiveAvClass wrapped in an RCnetSumFBClass feedback loop. The Av stage
% is forced to the same DC gain that the earlier Gm2 + Thevenin version
% provided.
%
% NOTE:
% GmClass emits a current-domain output while RCnetSumFBClass accepts
% voltage-domain inputs, so this experiment inserts TheveninClass bridges
% at those interfaces to stay within the framework's legal signal routing.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
amplitude = 0.9;
Fin = 10e3;
VCM = 0.9;
CL = 1e-12;

Av_total = 100; %#ok<NASGU>
GBW = 10e6;
Cc = 1e-12;

Gm_min = GBW*2*pi*Cc;
Av1_min = 10;
K = 1/Cc;
Av2_min = 10;
fnd_min = 3*GBW;

dump_dir = fullfile(repo_root, "dump", "gm_rcsumfb_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% EXTRACT REFERENCE STAGE TARGETS FROM THE TWO-STAGE OTA EXAMPLE
ref_model = "gm_rcsumfb_reference_tmp";
try
    open_system(new_system(ref_model));
catch
    close_system(ref_model, 0);
    open_system(new_system(ref_model));
end

integ_ref = integIVzClass("integ_ref", K, Av2_min, fnd_min, CL, 1, ref_model);
gm1_ref = GmClass("gm1_ref", Gm_min, Av1_min, 0, integ_ref.Cout, ref_model);

gm1_target = gm1_ref.Gm;
gm1_rout_target = gm1_ref.Rout;
gm1_cin_target = gm1_ref.inherent_Cin;
gm1_cout_target = gm1_ref.inherent_Cout;

gm2_target = integ_ref.Gm;
gm2_rout_target = integ_ref.Rout;
gm2_cin_target = integ_ref.inherent_Cin;
gm2_cout_target = integ_ref.inherent_Cout;
cc_target = integ_ref.chart.Cc;
av2_dc_target = gm2_target*gm2_rout_target;

close_system(ref_model, 0);

%% CREATE SOFT CELL MODEL
mymodel = "Amplifier_gm_rcsumfb_experiment";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

sine1 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);
in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, mymodel);
out_sink = IVSink("out_sink", "voltage", Inf, CL, 1, mymodel);

Gm1 = GmClass("Gm1", gm1_target, 0, 0, 0, mymodel);
Gm1.backannotate_Gm(gm1_target);
Gm1.backannotate_Rout(gm1_rout_target);
Gm1.backannotate_inherent_Cin(gm1_cin_target);
Gm1.backannotate_inherent_Cout(gm1_cout_target);

gm1_bridge = TheveninClass("gm1_bridge", mymodel);

% RCnetSumFBClass enforces the PDK resistor floor during construction, so
% seed it with the minimum legal resistor and then override the behavioral
% parameters back to the requested 1-ohm forward arm.
sum_fb = RCnetSumFBClass( ...
    "sum_fb", {"+", "-"}, [10 Inf], [0 cc_target], Inf, 0, "voltage", 1, mymodel);
% sum_fb.R = [10 Inf];
% sum_fb.C = [0 cc_target];
% sum_fb.RL = Inf;
% sum_fb.CL = 0;
% sum_fb.Rin = [10 Inf];
% sum_fb.Cin = [0 0];
% sum_fb.Rout = 1;
% sum_fb.Cout = cc_target;
% sum_fb.inherent_Rin = [10 Inf];
% sum_fb.inherent_Cin = [0 0];
% sum_fb.inherent_Rout = 1;
% sum_fb.inherent_Cout = cc_target;
% sum_fb.set_Av(1, 1);
% sum_fb.set_Av(-cc_target, 2);
% sum_fb.set_BW(1/(2*pi*cc_target));

Av2 = ActiveAvClass("Av2", 10, GBW, cc_target, CL, "N", 1, mymodel);
Av2.set_Av(av2_dc_target);

%% ROUTE THE MODEL
series_route(sine1, 1, in_sink, 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(Gm1, 1, gm1_bridge, 1, mymodel);
series_route(gm1_bridge, 1, sum_fb, 1, mymodel);
series_route(sum_fb, 1, Av2, 1, mymodel);
series_route(Av2, 1, sum_fb, 2, mymodel);
series_route(Av2, 1, out_sink, 1, mymodel);

cell_array = {Gm1, gm1_bridge, sum_fb, Av2};
H = connect_route(cell_array, Gm1, 1, Av2, 1);
H_gm1_out = connect_route(cell_array, Gm1, 1, Gm1, 1);

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel);

%% PLOT AC RESPONSE
fig = figure('Visible', 'on', 'Name', 'Gm + RCnetSumFB frequency response');
ac = bodeplot(H);
setoptions(ac, 'FreqUnits', 'Hz', 'PhaseWrapping', 'on');
grid on
title('Gm1 -> ActiveAv second stage with RCnetSumFB wrapper')
drawnow;
print(fig, fullfile(dump_dir, "gm_rcsumfb_activeav_frequency_response.png"), '-dpng', '-r150');

freq_hz = logspace(1, 9, 800);
freq_rad = 2*pi*freq_hz;
[mag_sys, phase_sys] = bode(H, freq_rad);
mag_sys = squeeze(mag_sys);
phase_sys = squeeze(phase_sys);
writematrix([freq_hz(:), 20*log10(abs(mag_sys(:))), phase_sys(:)], ...
    fullfile(dump_dir, "gm_rcsumfb_activeav_frequency_response.csv"));

[mag_gm1, phase_gm1] = bode(H_gm1_out, freq_rad);
mag_gm1 = squeeze(mag_gm1);
phase_gm1 = squeeze(phase_gm1);
writematrix([freq_hz(:), 20*log10(abs(mag_gm1(:))), phase_gm1(:)], ...
    fullfile(dump_dir, "gm1_output_frequency_response.csv"));

fig_gm1 = figure('Visible', 'on', 'Name', 'Gm1 output frequency response');
subplot(2, 1, 1);
semilogx(freq_hz, 20*log10(abs(mag_gm1)), 'LineWidth', 1.2);
grid on
ylabel('Magnitude (dB)');
title('Frequency response at Gm1 output');

subplot(2, 1, 2);
semilogx(freq_hz, phase_gm1, 'LineWidth', 1.2);
grid on
xlabel('Frequency (Hz)');
ylabel('Phase (deg)');

drawnow;
print(fig_gm1, fullfile(dump_dir, "gm1_output_frequency_response.png"), '-dpng', '-r150');
% close(fig);
% close(fig_gm1);

ac_BW = bandwidth(H)/2/pi;
ac_GBW = getGainCrossover(H, 1)/2/pi;
ac_Av = dcgain(H);

fprintf("Reference targets from two-stage OTA example:\n");
fprintf("gm1 = %sS\n", num2spectre(gm1_target));
fprintf("gm2 = %sS\n", num2spectre(gm2_target));
fprintf("gm2*Rout target = %sV/V\n", num2spectre(av2_dc_target));
fprintf("Cc  = %sF\n\n", num2spectre(cc_target));

fprintf("Predicted AC response of Gm + ActiveAv + RCnetSumFB experiment:\n");
fprintf("Bandwidth = %sHz\n", num2spectre(ac_BW));
if isfinite(ac_GBW)
    fprintf("GBW = %sHz\n", num2spectre(ac_GBW));
else
    fprintf("GBW = no unity-gain crossover found\n");
end
fprintf("DC Gain = %sdB\n\n", num2spectre(20*log10(ac_Av)));

fprintf("Saved model: %s.slx\n", mymodel);
fprintf("Saved plot : %s\n", fullfile(dump_dir, "gm_rcsumfb_activeav_frequency_response.png"));
