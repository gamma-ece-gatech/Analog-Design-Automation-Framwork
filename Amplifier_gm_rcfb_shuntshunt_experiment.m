%% Behavioral experiment: compare shunt-shunt shell against existing RC feedback shells
% This script reuses the same two-stage OTA targets as the
% Amplifier_gm_rcfb_shell_experiment flow, then compares:
%   1) the explicit RCnetSumFB + ActiveAv loop
%   2) the new RCFBShuntShuntClass + explicit ActiveAv loop
%   3) the collapsed RCFBVoltageGainShellClass wrapper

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

GBW = 10e6;
Cc = 1e-12;

Gm_min = GBW * 2 * pi * Cc;
Av1_min = 10;
K = 1 / Cc;
Av2_min = 10;
fnd_min = 3 * GBW;

dump_dir = fullfile(repo_root, "dump", "gm_rcfb_shuntshunt_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% EXTRACT REFERENCE TARGETS
ref_model = "gm_rcfb_shuntshunt_reference_tmp";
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
cc_target = integ_ref.chart.Cc;
av2_dc_target = gm2_target * gm2_rout_target;

close_system(ref_model, 0);

%% BUILD EXPLICIT REFERENCE LOOP
explicit_model = "Amplifier_gm_rcfb_shuntshunt_explicit";
try
    open_system(new_system(explicit_model));
catch
    close_system(explicit_model, 0);
    open_system(new_system(explicit_model));
end

sine_explicit = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, explicit_model);
in_sink_explicit = IVSink("in_sink", "voltage", Inf, 0, 1, explicit_model); %#ok<NASGU>
out_sink_explicit = IVSink("out_sink", "voltage", Inf, CL, 1, explicit_model); %#ok<NASGU>

gm1_explicit = GmClass("Gm1", gm1_target, 0, 0, 0, explicit_model);
gm1_explicit.backannotate_Gm(gm1_target);
gm1_explicit.backannotate_Rout(gm1_rout_target);
gm1_explicit.backannotate_inherent_Cin(gm1_cin_target);
gm1_explicit.backannotate_inherent_Cout(gm1_cout_target);

gm1_bridge_explicit = TheveninClass("gm1_bridge", explicit_model);
sum_fb_explicit = RCnetSumFBClass("sum_fb", {"+", "-"}, [10 Inf], [0 cc_target], Inf, 0, "voltage", 1, explicit_model);
av2_explicit = ActiveAvClass("Av2", 10, GBW, cc_target, CL, "N", 1, explicit_model);
av2_explicit.set_Av(av2_dc_target);

series_route(sine_explicit, 1, in_sink_explicit, 1, explicit_model);
series_route(sine_explicit, 1, gm1_explicit, 1, explicit_model);
series_route(gm1_explicit, 1, gm1_bridge_explicit, 1, explicit_model);
series_route(gm1_bridge_explicit, 1, sum_fb_explicit, 1, explicit_model);
series_route(sum_fb_explicit, 1, av2_explicit, 1, explicit_model);
series_route(av2_explicit, 1, sum_fb_explicit, 2, explicit_model);
series_route(av2_explicit, 1, out_sink_explicit, 1, explicit_model);

explicit_cells = {gm1_explicit, gm1_bridge_explicit, sum_fb_explicit, av2_explicit};
H_explicit = connect_route(explicit_cells, gm1_explicit, 1, av2_explicit, 1);

Simulink.BlockDiagram.arrangeSystem(explicit_model);
save_system(explicit_model);

%% BUILD SHUNT-SHUNT LOOP
shunt_model = "Amplifier_gm_rcfb_shuntshunt_wrapper";
try
    open_system(new_system(shunt_model));
catch
    close_system(shunt_model, 0);
    open_system(new_system(shunt_model));
end

sine_shunt = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, shunt_model);
in_sink_shunt = IVSink("in_sink", "voltage", Inf, 0, 1, shunt_model); %#ok<NASGU>
out_sink_shunt = IVSink("out_sink", "voltage", Inf, CL, 1, shunt_model); %#ok<NASGU>

gm1_shunt = GmClass("Gm1", gm1_target, 0, 0, 0, shunt_model);
gm1_shunt.backannotate_Gm(gm1_target);
gm1_shunt.backannotate_Rout(gm1_rout_target);
gm1_shunt.backannotate_inherent_Cin(gm1_cin_target);
gm1_shunt.backannotate_inherent_Cout(gm1_cout_target);
gm1_shunt.set_Gm(-gm1_target);

gm1_bridge_shunt = TheveninClass("gm1_bridge", shunt_model);
sum_fb_shunt = RCFBShuntShuntClass("sum_fb", {"+", "-"}, [10 Inf], [0 cc_target], Inf, 0, "voltage", 1, shunt_model);
av2_shunt = ActiveAvClass("Av2", 10, GBW, cc_target, CL, "N", 1, shunt_model);
av2_shunt.set_Av(-av2_dc_target);

series_route(sine_shunt, 1, in_sink_shunt, 1, shunt_model);
series_route(sine_shunt, 1, gm1_shunt, 1, shunt_model);
series_route(gm1_shunt, 1, gm1_bridge_shunt, 1, shunt_model);
series_route(gm1_bridge_shunt, 1, sum_fb_shunt, 1, shunt_model);
series_route(sum_fb_shunt, 1, av2_shunt, 1, shunt_model);
series_route(av2_shunt, 1, sum_fb_shunt, 2, shunt_model);
series_route(av2_shunt, 1, out_sink_shunt, 1, shunt_model);

shunt_cells = {gm1_shunt, gm1_bridge_shunt, sum_fb_shunt, av2_shunt};
H_shunt = connect_route(shunt_cells, gm1_shunt, 1, av2_shunt, 1);

Simulink.BlockDiagram.arrangeSystem(shunt_model);
save_system(shunt_model);

%% BUILD COLLAPSED SHELL LOOP
shell_model = "Amplifier_gm_rcfb_shuntshunt_shell";
try
    open_system(new_system(shell_model));
catch
    close_system(shell_model, 0);
    open_system(new_system(shell_model));
end

sine_shell = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, shell_model);
in_sink_shell = IVSink("in_sink", "voltage", Inf, 0, 1, shell_model); %#ok<NASGU>
out_sink_shell = IVSink("out_sink", "voltage", Inf, CL, 1, shell_model); %#ok<NASGU>

gm1_shell = GmClass("Gm1", gm1_target, 0, 0, 0, shell_model);
gm1_shell.backannotate_Gm(gm1_target);
gm1_shell.backannotate_Rout(gm1_rout_target);
gm1_shell.backannotate_inherent_Cin(gm1_cin_target);
gm1_shell.backannotate_inherent_Cout(gm1_cout_target);

gm1_bridge_shell = TheveninClass("gm1_bridge", shell_model);
pattern = detect_rcfb_voltage_gain_patterns(explicit_cells);
if isempty(pattern)
    error('No RC feedback voltage gain pattern was detected in the explicit model.');
end
rcfb_shell = build_rcfb_voltage_gain_shell_from_pattern("rcfb_shell", pattern(1), shell_model);

series_route(sine_shell, 1, in_sink_shell, 1, shell_model);
series_route(sine_shell, 1, gm1_shell, 1, shell_model);
series_route(gm1_shell, 1, gm1_bridge_shell, 1, shell_model);
series_route(gm1_bridge_shell, 1, rcfb_shell, 1, shell_model);
series_route(rcfb_shell, 1, out_sink_shell, 1, shell_model);

shell_cells = {gm1_shell, gm1_bridge_shell, rcfb_shell};
H_shell = connect_route(shell_cells, gm1_shell, 1, rcfb_shell, 1);

Simulink.BlockDiagram.arrangeSystem(shell_model);
save_system(shell_model);

%% PLOT AND EXPORT COMPARISON
freq_hz = logspace(1, 9, 800);
freq_rad = 2 * pi * freq_hz;

[mag_explicit, phase_explicit] = bode(H_explicit, freq_rad);
mag_explicit = squeeze(mag_explicit);
phase_explicit = squeeze(phase_explicit);

[mag_shunt, phase_shunt] = bode(H_shunt, freq_rad);
mag_shunt = squeeze(mag_shunt);
phase_shunt = squeeze(phase_shunt);

[mag_shell, phase_shell] = bode(H_shell, freq_rad);
mag_shell = squeeze(mag_shell);
phase_shell = squeeze(phase_shell);

writematrix([ ...
    freq_hz(:), ...
    20 * log10(abs(mag_explicit(:))), phase_explicit(:), ...
    20 * log10(abs(mag_shunt(:))), phase_shunt(:), ...
    20 * log10(abs(mag_shell(:))), phase_shell(:)], ...
    fullfile(dump_dir, "explicit_vs_shunt_vs_shell_frequency_response.csv"));

fig = figure('Visible', 'on', 'Name', 'Explicit vs shunt-shunt vs shell RC feedback response');
subplot(2, 1, 1);
semilogx(freq_hz, 20 * log10(abs(mag_explicit)), 'LineWidth', 1.2);
hold on;
semilogx(freq_hz, 20 * log10(abs(mag_shunt)), '--', 'LineWidth', 1.2);
semilogx(freq_hz, 20 * log10(abs(mag_shell)), ':', 'LineWidth', 1.4);
grid on
ylabel('Magnitude (dB)');
title('Explicit RC loop vs shunt-shunt shell vs collapsed shell');
legend('Explicit loop', 'Shunt-shunt + Av2', 'Collapsed shell', 'Location', 'best');

subplot(2, 1, 2);
semilogx(freq_hz, phase_explicit, 'LineWidth', 1.2);
hold on;
semilogx(freq_hz, phase_shunt, '--', 'LineWidth', 1.2);
semilogx(freq_hz, phase_shell, ':', 'LineWidth', 1.4);
grid on
xlabel('Frequency (Hz)');
ylabel('Phase (deg)');
legend('Explicit loop', 'Shunt-shunt + Av2', 'Collapsed shell', 'Location', 'best');

drawnow;
print(fig, fullfile(dump_dir, "explicit_vs_shunt_vs_shell_frequency_response.png"), '-dpng', '-r150');

dc_gain_explicit = dcgain(H_explicit);
dc_gain_shunt = dcgain(H_shunt);
dc_gain_shell = dcgain(H_shell);

gbw_explicit = local_safe_gbw(H_explicit);
gbw_shunt = local_safe_gbw(H_shunt);
gbw_shell = local_safe_gbw(H_shell);

mag_err_shunt_db = max(abs(20 * log10(abs(mag_shunt)) - 20 * log10(abs(mag_explicit))));
mag_err_shell_db = max(abs(20 * log10(abs(mag_shell)) - 20 * log10(abs(mag_explicit))));
phase_err_shunt_deg = max(abs(phase_shunt - phase_explicit));
phase_err_shell_deg = max(abs(phase_shell - phase_explicit));

fprintf("Reference targets:\n");
fprintf("  gm1 target     = %sS\n", num2spectre(gm1_target));
fprintf("  gm1 Rout       = %sOhm\n", num2spectre(gm1_rout_target));
fprintf("  gm2*Rout       = %sV/V\n", num2spectre(av2_dc_target));
fprintf("  Cc             = %sF\n\n", num2spectre(cc_target));

fprintf("Explicit loop:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_explicit))));
fprintf("  GBW     = %sHz\n\n", num2spectre(gbw_explicit));

fprintf("Shunt-shunt shell + Av2:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_shunt))));
fprintf("  GBW     = %sHz\n", num2spectre(gbw_shunt));
fprintf("  Max |mag error| vs explicit   = %sdB\n", num2spectre(mag_err_shunt_db));
fprintf("  Max |phase error| vs explicit = %sdeg\n\n", num2spectre(phase_err_shunt_deg));

fprintf("Collapsed shell:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_shell))));
fprintf("  GBW     = %sHz\n", num2spectre(gbw_shell));
fprintf("  Max |mag error| vs explicit   = %sdB\n", num2spectre(mag_err_shell_db));
fprintf("  Max |phase error| vs explicit = %sdeg\n\n", num2spectre(phase_err_shell_deg));

fprintf("Saved plot : %s\n", fullfile(dump_dir, "explicit_vs_shunt_vs_shell_frequency_response.png"));
fprintf("Saved data : %s\n", fullfile(dump_dir, "explicit_vs_shunt_vs_shell_frequency_response.csv"));

function gbw = local_safe_gbw(sys_tf)
    try
        gbw = getGainCrossover(sys_tf, 1) / 2 / pi;
    catch
        gbw = Inf;
    end
end
