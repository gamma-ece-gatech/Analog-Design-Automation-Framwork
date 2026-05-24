%% Behavioral experiment: replace Av2 with Gm2 + Thevenin in shunt-shunt loop
% This script reuses the same shunt-shunt feedback setup as the current
% RCFBShuntShunt experiment, then compares:
%   1) shunt-shunt loop with ActiveAvClass second stage
%   2) shunt-shunt loop with GmClass + TheveninClass second stage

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

GBW = 50e6;
Cc = 1e-12;

Gm_min = GBW * 2 * pi * Cc;
Av1_min = 10;
K = 1 / Cc;
Av2_min = 10;
fnd_min = 3 * GBW;

dump_dir = fullfile(repo_root, "dump", "gm_rcfb_shuntshunt_gm2_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% EXTRACT REFERENCE TARGETS
ref_model = "gm_rcfb_shuntshunt_gm2_reference_tmp";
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
av2_dc_target = gm2_target * gm2_rout_target;

close_system(ref_model, 0);

%% BUILD SHUNT-SHUNT LOOP WITH ActiveAv
active_model = "Amplifier_gm_rcfb_shuntshunt_activeav";
try
    open_system(new_system(active_model));
catch
    close_system(active_model, 0);
    open_system(new_system(active_model));
end

sine_active = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, active_model);
in_sink_active = IVSink("in_sink", "voltage", Inf, 0, 1, active_model); %#ok<NASGU>
out_sink_active = IVSink("out_sink", "voltage", Inf, CL, 1, active_model); %#ok<NASGU>

gm1_active = GmClass("Gm1", gm1_target, 0, 0, 0, active_model);
gm1_active.backannotate_Gm(gm1_target);
gm1_active.backannotate_Rout(gm1_rout_target);
gm1_active.backannotate_inherent_Cin(gm1_cin_target);
gm1_active.backannotate_inherent_Cout(gm1_cout_target);
gm1_active.set_Gm(-gm1_target);

gm1_bridge_active = TheveninClass("gm1_bridge", active_model);
sum_fb_active = RCFBShuntShuntClass("sum_fb", {"+", "-"}, [10 Inf], [0 cc_target], Inf, 0, "voltage", 1, active_model);
av2_active = ActiveAvClass("Av2", 10, GBW, cc_target, CL, "N", 1, active_model);
av2_active.set_Av(-av2_dc_target);

series_route(sine_active, 1, in_sink_active, 1, active_model);
series_route(sine_active, 1, gm1_active, 1, active_model);
series_route(gm1_active, 1, gm1_bridge_active, 1, active_model);
series_route(gm1_bridge_active, 1, sum_fb_active, 1, active_model);
series_route(sum_fb_active, 1, av2_active, 1, active_model);
series_route(av2_active, 1, sum_fb_active, 2, active_model);
series_route(av2_active, 1, out_sink_active, 1, active_model);

active_cells = {gm1_active, gm1_bridge_active, sum_fb_active, av2_active};
H_active = connect_route(active_cells, gm1_active, 1, av2_active, 1);

Simulink.BlockDiagram.arrangeSystem(active_model);
save_system(active_model);

%% BUILD SHUNT-SHUNT LOOP WITH Gm2 + Thevenin
gm2_model = "Amplifier_gm_rcfb_shuntshunt_gm2";
try
    open_system(new_system(gm2_model));
catch
    close_system(gm2_model, 0);
    open_system(new_system(gm2_model));
end

sine_gm2 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, gm2_model);
in_sink_gm2 = IVSink("in_sink", "voltage", Inf, 0, 1, gm2_model); %#ok<NASGU>
out_sink_gm2 = IVSink("out_sink", "voltage", Inf, CL, 1, gm2_model); %#ok<NASGU>

gm1_gm2 = GmClass("Gm1", gm1_target, 0, 0, 0, gm2_model);
gm1_gm2.backannotate_Gm(gm1_target);
gm1_gm2.backannotate_Rout(gm1_rout_target);
gm1_gm2.backannotate_inherent_Cin(gm1_cin_target);
gm1_gm2.backannotate_inherent_Cout(gm1_cout_target);
gm1_gm2.set_Gm(-gm1_target);

gm1_bridge_gm2 = TheveninClass("gm1_bridge", gm2_model);
sum_fb_gm2 = RCFBShuntShuntClass("sum_fb", {"+", "-"}, [10 Inf], [0 cc_target], Inf, 0, "voltage", 1, gm2_model);

gm2_stage = GmClass("Gm2", abs(gm2_target), abs(av2_dc_target), GBW, CL, gm2_model);
gm2_stage.backannotate_Gm(gm2_target);
gm2_stage.backannotate_Rout(gm2_rout_target);
gm2_stage.backannotate_inherent_Cin(gm2_cin_target);
gm2_stage.backannotate_inherent_Cout(gm2_cout_target);
gm2_stage.set_Gm(-gm2_target);

gm2_bridge = TheveninClass("gm2_bridge", gm2_model);

series_route(sine_gm2, 1, in_sink_gm2, 1, gm2_model);
series_route(sine_gm2, 1, gm1_gm2, 1, gm2_model);
series_route(gm1_gm2, 1, gm1_bridge_gm2, 1, gm2_model);
series_route(gm1_bridge_gm2, 1, sum_fb_gm2, 1, gm2_model);
series_route(sum_fb_gm2, 1, gm2_stage, 1, gm2_model);
series_route(gm2_stage, 1, gm2_bridge, 1, gm2_model);
series_route(gm2_bridge, 1, sum_fb_gm2, 2, gm2_model);
series_route(gm2_bridge, 1, out_sink_gm2, 1, gm2_model);

gm2_cells = {gm1_gm2, gm1_bridge_gm2, sum_fb_gm2, gm2_stage, gm2_bridge};
H_gm2 = connect_route(gm2_cells, gm1_gm2, 1, gm2_bridge, 1);

Simulink.BlockDiagram.arrangeSystem(gm2_model);
save_system(gm2_model);

%% PLOT AND EXPORT COMPARISON
freq_hz = logspace(1, 9, 800);
freq_rad = 2 * pi * freq_hz;

[mag_active, phase_active] = bode(H_active, freq_rad);
mag_active = squeeze(mag_active);
phase_active = squeeze(phase_active);

[mag_gm2, phase_gm2] = bode(H_gm2, freq_rad);
mag_gm2 = squeeze(mag_gm2);
phase_gm2 = squeeze(phase_gm2);

writematrix([ ...
    freq_hz(:), ...
    20 * log10(abs(mag_active(:))), phase_active(:), ...
    20 * log10(abs(mag_gm2(:))), phase_gm2(:)], ...
    fullfile(dump_dir, "activeav_vs_gm2_thevenin_frequency_response.csv"));

fig = figure('Visible', 'on', 'Name', 'ActiveAv vs Gm2+Thevenin shunt-shunt response');
subplot(2, 1, 1);
semilogx(freq_hz, 20 * log10(abs(mag_active)), 'LineWidth', 1.2);
hold on;
semilogx(freq_hz, 20 * log10(abs(mag_gm2)), '--', 'LineWidth', 1.2);
grid on
ylabel('Magnitude (dB)');
title('Shunt-shunt loop: ActiveAv vs Gm2 + Thevenin');
legend('ActiveAv second stage', 'Gm2 + Thevenin second stage', 'Location', 'best');

subplot(2, 1, 2);
semilogx(freq_hz, phase_active, 'LineWidth', 1.2);
hold on;
semilogx(freq_hz, phase_gm2, '--', 'LineWidth', 1.2);
grid on
xlabel('Frequency (Hz)');
ylabel('Phase (deg)');
legend('ActiveAv second stage', 'Gm2 + Thevenin second stage', 'Location', 'best');

drawnow;
print(fig, fullfile(dump_dir, "activeav_vs_gm2_thevenin_frequency_response.png"), '-dpng', '-r150');

dc_gain_active = dcgain(H_active);
dc_gain_gm2 = dcgain(H_gm2);
gbw_active = local_safe_gbw(H_active);
gbw_gm2 = local_safe_gbw(H_gm2);

mag_err_db = max(abs(20 * log10(abs(mag_gm2)) - 20 * log10(abs(mag_active))));
phase_err_deg = max(abs(phase_gm2 - phase_active));

fprintf("Reference targets:\n");
fprintf("  gm1 target     = %sS\n", num2spectre(gm1_target));
fprintf("  gm2 target     = %sS\n", num2spectre(gm2_target));
fprintf("  gm2 Rout       = %sOhm\n", num2spectre(gm2_rout_target));
fprintf("  gm2*Rout       = %sV/V\n", num2spectre(av2_dc_target));
fprintf("  Cc             = %sF\n\n", num2spectre(cc_target));

fprintf("Shunt-shunt + ActiveAv:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_active))));
fprintf("  GBW     = %sHz\n\n", num2spectre(gbw_active));

fprintf("Shunt-shunt + Gm2 + Thevenin:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_gm2))));
fprintf("  GBW     = %sHz\n", num2spectre(gbw_gm2));
fprintf("  Max |mag error| vs ActiveAv   = %sdB\n", num2spectre(mag_err_db));
fprintf("  Max |phase error| vs ActiveAv = %sdeg\n\n", num2spectre(phase_err_deg));

fprintf("Saved plot : %s\n", fullfile(dump_dir, "activeav_vs_gm2_thevenin_frequency_response.png"));
fprintf("Saved data : %s\n", fullfile(dump_dir, "activeav_vs_gm2_thevenin_frequency_response.csv"));

function gbw = local_safe_gbw(sys_tf)
    try
        gbw = getGainCrossover(sys_tf, 1) / 2 / pi;
    catch
        gbw = Inf;
    end
end
