%% Behavioral experiment: collapse RCnet feedback around a voltage gain chain
% This script builds an explicit RCnetSumFB + ActiveAv loop, detects the
% RC-feedback-around-voltage-gain pattern, then rebuilds the same stage as
% a single RCFBVoltageGainShellClass. The shell intentionally presents an
% open input and ideal output so it does not load the upstream stage.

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

dump_dir = fullfile(repo_root, "dump", "gm_rcfb_shell_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% EXTRACT REFERENCE STAGE TARGETS FROM THE TWO-STAGE OTA EXAMPLE
ref_model = "gm_rcfb_shell_reference_tmp";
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

%% BUILD THE EXPLICIT MODEL
explicit_model = "Amplifier_gm_rcfb_shell_explicit";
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

sum_fb_explicit = RCnetSumFBClass( ...
    "sum_fb", {"+", "-"}, [10 Inf], [0 cc_target], Inf, 0, "voltage", 1, explicit_model);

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

%% DETECT AND COLLAPSE THE FEEDBACK PATTERN
patterns = detect_rcfb_voltage_gain_patterns(explicit_cells);
if isempty(patterns)
    error('No RC feedback voltage gain pattern was detected in the explicit model.');
end

pattern = patterns(1);

shell_model = "Amplifier_gm_rcfb_shell_wrapper";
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
rcfb_shell = build_rcfb_voltage_gain_shell_from_pattern("rcfb_shell", pattern, shell_model);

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

[mag_shell, phase_shell] = bode(H_shell, freq_rad);
mag_shell = squeeze(mag_shell);
phase_shell = squeeze(phase_shell);

writematrix([ ...
    freq_hz(:), ...
    20 * log10(abs(mag_explicit(:))), phase_explicit(:), ...
    20 * log10(abs(mag_shell(:))), phase_shell(:)], ...
    fullfile(dump_dir, "explicit_vs_shell_frequency_response.csv"));

fig = figure('Visible', 'on', 'Name', 'Explicit vs shell RC feedback response');
subplot(2, 1, 1);
semilogx(freq_hz, 20 * log10(abs(mag_explicit)), 'LineWidth', 1.2);
hold on;
semilogx(freq_hz, 20 * log10(abs(mag_shell)), '--', 'LineWidth', 1.2);
grid on
ylabel('Magnitude (dB)');
title('Explicit RCnet feedback loop vs collapsed shell');
legend('Explicit loop', 'Collapsed shell', 'Location', 'best');

subplot(2, 1, 2);
semilogx(freq_hz, phase_explicit, 'LineWidth', 1.2);
hold on;
semilogx(freq_hz, phase_shell, '--', 'LineWidth', 1.2);
grid on
xlabel('Frequency (Hz)');
ylabel('Phase (deg)');
legend('Explicit loop', 'Collapsed shell', 'Location', 'best');

drawnow;
print(fig, fullfile(dump_dir, "explicit_vs_shell_frequency_response.png"), '-dpng', '-r150');

dc_gain_explicit = dcgain(H_explicit);
dc_gain_shell = dcgain(H_shell);
gbw_explicit = local_safe_gbw(H_explicit);
gbw_shell = local_safe_gbw(H_shell);

fprintf("Detected RC feedback pattern:\n");
fprintf("  upstream source = %s\n", pattern.upstream_cell.unique_name);
fprintf("  gain chain      = %s\n", strjoin(string(cellfun(@(c) c.unique_name, pattern.gain_chain, 'UniformOutput', false)), " -> "));
fprintf("  upstream Rout   = %sOhm\n", num2spectre(pattern.upstream_Rout));
fprintf("  chain DC gain   = %sV/V\n", num2spectre(pattern.chain_dc_gain));
if isfinite(pattern.chain_gbw)
    fprintf("  chain GBW       = %sHz\n", num2spectre(pattern.chain_gbw));
else
    fprintf("  chain GBW       = not found\n");
end
fprintf("  R arm values    = [%s %s] Ohm\n", num2spectre(pattern.R(1)), num2spectre(pattern.R(2)));
fprintf("  C arm values    = [%s %s] F\n\n", num2spectre(pattern.C(1)), num2spectre(pattern.C(2)));

fprintf("Explicit loop:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_explicit))));
fprintf("  GBW     = %sHz\n\n", num2spectre(gbw_explicit));

fprintf("Collapsed shell:\n");
fprintf("  DC gain = %sdB\n", num2spectre(20 * log10(abs(dc_gain_shell))));
fprintf("  GBW     = %sHz\n\n", num2spectre(gbw_shell));

fprintf("Saved plot : %s\n", fullfile(dump_dir, "explicit_vs_shell_frequency_response.png"));
fprintf("Saved data : %s\n", fullfile(dump_dir, "explicit_vs_shell_frequency_response.csv"));

function gbw = local_safe_gbw(sys_tf)
    try
        gbw = getGainCrossover(sys_tf, 1) / 2 / pi;
    catch
        gbw = Inf;
    end
end
