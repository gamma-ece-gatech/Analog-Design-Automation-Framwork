%% Sample script for Miller-compensated OTA design variants
% This script is a behavioral architecture study for four OTA families:
%   1) two-stage Gm -> integIVz
%   2) two-stage Gm -> RCFBShuntShunt -> Gm -> Thevenin
%   3) three-stage Gm -> RCFBShuntShunt -> Gm -> integIVz
%   4) three-stage Gm -> RCFBShuntShunt -> Gm -> RCFBShuntShunt -> Gm -> Thevenin
%
% The goal is to document how the current framework assembles Miller and
% nested-Miller OTA-like structures at the behavioral-routing level.

clear; clc; fclose('all');

repo_root = fileparts(mfilename('fullpath'));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
params = struct();
params.amplitude = 0.9;
params.Fin = 10e3;
params.VCM = 0.9;
params.CL = 1e-12;

params.GBW = 50e6;
params.Cc_outer = 1e-12;
params.Cc_inner = 0.5e-12;

params.Av_stage_min = 10;
params.Av_final_min = 10;
params.fnd_multiplier = 3;

params.Gm_outer_min = params.GBW * 2 * pi * params.Cc_outer;
params.Gm_inner_min = params.GBW * 2 * pi * params.Cc_inner;
params.K_outer = 1 / params.Cc_outer;
params.K_inner = 1 / params.Cc_inner;

dump_dir = fullfile(repo_root, "dump", "miller_ota_family_sample");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

results = repmat(local_empty_result(), 1, 4);

%% DESIGN 1: TWO-STAGE Gm -> integIVz
results(1) = local_build_two_stage_gm_integ(repo_root, params);

%% DESIGN 2: TWO-STAGE Gm -> RCFBShuntShunt -> Gm -> Thevenin
results(2) = local_build_two_stage_shunt_gm(repo_root, params);

%% DESIGN 3: THREE-STAGE Gm -> RCFBShuntShunt -> Gm -> integIVz
results(3) = local_build_three_stage_shunt_gm_integ(repo_root, params);

%% DESIGN 4: THREE-STAGE Gm -> RCFBShuntShunt -> Gm -> RCFBShuntShunt -> Gm -> Thevenin
results(4) = local_build_three_stage_nested_shunt_gm(repo_root, params);

%% PLOT AND EXPORT
freq_hz = logspace(1, 9, 800);
freq_rad = 2 * pi * freq_hz;
csv_data = freq_hz(:);

fig = figure('Visible', 'on', 'Name', 'Miller OTA family comparison');
ax1 = subplot(2, 1, 1);
hold on;
for i = 1:length(results)
    [mag, phase] = bode(results(i).H, freq_rad);
    results(i).mag_db = 20 * log10(abs(squeeze(mag)));
    results(i).phase_deg = squeeze(phase);
    semilogx(freq_hz, results(i).mag_db, 'LineWidth', 1.2);
    csv_data = [csv_data, results(i).mag_db(:), results(i).phase_deg(:)]; %#ok<AGROW>
end
grid on
ylabel('Magnitude (dB)');
title('Miller OTA family response comparison');
legend({results.label}, 'Location', 'best');
local_apply_log_freq_axis(ax1, freq_hz);

ax2 = subplot(2, 1, 2);
hold on;
for i = 1:length(results)
    semilogx(freq_hz, results(i).phase_deg, 'LineWidth', 1.2);
end
grid on
xlabel('Frequency (Hz)');
ylabel('Phase (deg)');
legend({results.label}, 'Location', 'best');
local_apply_log_freq_axis(ax2, freq_hz);

drawnow;
print(fig, fullfile(dump_dir, "miller_ota_family_frequency_response.png"), '-dpng', '-r150');
writematrix(csv_data, fullfile(dump_dir, "miller_ota_family_frequency_response.csv"));

for i = 1:length(results)
    fprintf("%s:\n", results(i).label);
    fprintf("  DC gain = %sdB\n", num2spectre(results(i).dc_gain_db));
    fprintf("  GBW     = %sHz\n", num2spectre(results(i).gbw_hz));
    if isempty(results(i).poles_hz)
        fprintf("  Poles   = none reported\n\n");
    else
        fprintf("  Poles   = %sHz\n\n", strjoin(compose("%s", num2spectre(results(i).poles_hz)), ", "));
    end
end

fprintf("Saved plot : %s\n", fullfile(dump_dir, "miller_ota_family_frequency_response.png"));
fprintf("Saved data : %s\n", fullfile(dump_dir, "miller_ota_family_frequency_response.csv"));

function result = local_build_two_stage_gm_integ(repo_root, params)
    model = "Amplifier_miller_family_two_stage_gm_integ";
    local_open_clean_model(model);

    sine1 = SineSource("sine1", params.Fin, 0, params.amplitude, params.VCM, "voltage", 1, model);
    in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, model); %#ok<NASGU>
    out_sink = IVSink("out_sink", "voltage", Inf, params.CL, 1, model); %#ok<NASGU>

    integ1 = integIVzClass("integ1", params.K_outer, params.Av_final_min, ...
        params.fnd_multiplier * params.GBW, params.CL, 1, model);
    gm1 = GmClass("Gm1", params.Gm_outer_min, params.Av_stage_min, 0, integ1.Cout, model);

    series_route(sine1, 1, in_sink, 1, model);
    series_route(sine1, 1, gm1, 1, model);
    series_route(gm1, 1, integ1, 1, model);
    series_route(integ1, 1, out_sink, 1, model);

    H = connect_route({gm1, integ1}, gm1, 1, integ1, 1);
    save_system(model, fullfile(repo_root, "models", model + ".slx"));

    result = local_collect_result("Design 1: Gm + integIVz", model, H);
end

function result = local_build_two_stage_shunt_gm(repo_root, params)
    model = "Amplifier_miller_family_two_stage_shunt_gm";
    local_open_clean_model(model);

    sine1 = SineSource("sine1", params.Fin, 0, params.amplitude, params.VCM, "voltage", 1, model);
    in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, model); %#ok<NASGU>
    out_sink = IVSink("out_sink", "voltage", Inf, params.CL, 1, model); %#ok<NASGU>

    gm1 = GmClass("Gm1", params.Gm_outer_min, params.Av_stage_min, 0, 0, model);
    gm1.set_Gm(-abs(gm1.Gm));

    gm1_bridge = TheveninClass("gm1_bridge", model);
    sum_fb = RCFBShuntShuntClass("sum_fb", {"+", "-"}, [10 Inf], [0 params.Cc_outer], ...
        Inf, 0, "voltage", 1, model);

    gm2 = GmClass("Gm2", params.Gm_outer_min, params.Av_final_min, 0, params.CL, model);
    gm2.set_Gm(-abs(gm2.Gm));
    gm2_bridge = TheveninClass("gm2_bridge", model);

    series_route(sine1, 1, in_sink, 1, model);
    series_route(sine1, 1, gm1, 1, model);
    series_route(gm1, 1, gm1_bridge, 1, model);
    series_route(gm1_bridge, 1, sum_fb, 1, model);
    series_route(sum_fb, 1, gm2, 1, model);
    series_route(gm2, 1, gm2_bridge, 1, model);
    series_route(gm2_bridge, 1, sum_fb, 2, model);
    series_route(gm2_bridge, 1, out_sink, 1, model);

    H = connect_route({gm1, gm1_bridge, sum_fb, gm2, gm2_bridge}, gm1, 1, gm2_bridge, 1);
    save_system(model, fullfile(repo_root, "models", model + ".slx"));

    result = local_collect_result("Design 2: Gm + shunt-shunt + Gm", model, H);
end

function result = local_build_three_stage_shunt_gm_integ(repo_root, params)
    model = "Amplifier_miller_family_three_stage_shunt_gm_integ";
    local_open_clean_model(model);

    sine1 = SineSource("sine1", params.Fin, 0, params.amplitude, params.VCM, "voltage", 1, model);
    in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, model); %#ok<NASGU>
    out_sink = IVSink("out_sink", "voltage", Inf, params.CL, 1, model); %#ok<NASGU>

    gm1 = GmClass("Gm1", params.Gm_outer_min, params.Av_stage_min, 0, 0, model);
    gm1.set_Gm(-abs(gm1.Gm));
    gm1_bridge = TheveninClass("gm1_bridge", model);

    sum_fb = RCFBShuntShuntClass("sum_fb", {"+", "-"}, [10 Inf], [0 params.Cc_outer], ...
        Inf, 0, "voltage", 1, model);

    integ3 = integIVzClass("integ3", params.K_inner, params.Av_final_min, ...
        params.fnd_multiplier * params.GBW, params.CL, 1, model);
    gm2 = GmClass("Gm2", params.Gm_inner_min, params.Av_stage_min, 0, integ3.Cout, model);
    gm2.set_Gm(-abs(gm2.Gm));

    series_route(sine1, 1, in_sink, 1, model);
    series_route(sine1, 1, gm1, 1, model);
    series_route(gm1, 1, gm1_bridge, 1, model);
    series_route(gm1_bridge, 1, sum_fb, 1, model);
    series_route(sum_fb, 1, gm2, 1, model);
    series_route(gm2, 1, integ3, 1, model);
    series_route(integ3, 1, sum_fb, 2, model);
    series_route(integ3, 1, out_sink, 1, model);

    H = connect_route({gm1, gm1_bridge, sum_fb, gm2, integ3}, gm1, 1, integ3, 1);
    save_system(model, fullfile(repo_root, "models", model + ".slx"));

    result = local_collect_result("Design 3: Gm + shunt-shunt + Gm + integIVz", model, H);
end

function result = local_build_three_stage_nested_shunt_gm(repo_root, params)
    model = "Amplifier_miller_family_three_stage_nested_shunt_gm";
    local_open_clean_model(model);

    sine1 = SineSource("sine1", params.Fin, 0, params.amplitude, params.VCM, "voltage", 1, model);
    in_sink = IVSink("in_sink", "voltage", Inf, 0, 1, model); %#ok<NASGU>
    out_sink = IVSink("out_sink", "voltage", Inf, params.CL, 1, model); %#ok<NASGU>

    gm1 = GmClass("Gm1", params.Gm_outer_min, params.Av_stage_min, 0, 0, model);
    gm1.set_Gm(-abs(gm1.Gm));
    gm1_bridge = TheveninClass("gm1_bridge", model);
    sum_fb_12 = RCFBShuntShuntClass("sum_fb_12", {"+", "-"}, [10 Inf], [0 params.Cc_outer], ...
        Inf, 0, "voltage", 1, model);

    gm2 = GmClass("Gm2", params.Gm_inner_min, params.Av_stage_min, 0, 0, model);
    gm2.set_Gm(-abs(gm2.Gm));
    gm2_bridge = TheveninClass("gm2_bridge", model);
    sum_fb_23 = RCFBShuntShuntClass("sum_fb_23", {"+", "-"}, [10 Inf], [0 params.Cc_inner], ...
        Inf, 0, "voltage", 1, model);

    gm3 = GmClass("Gm3", params.Gm_inner_min, params.Av_final_min, 0, params.CL, model);
    gm3.set_Gm(-abs(gm3.Gm));
    gm3_bridge = TheveninClass("gm3_bridge", model);

    series_route(sine1, 1, in_sink, 1, model);
    series_route(sine1, 1, gm1, 1, model);
    series_route(gm1, 1, gm1_bridge, 1, model);
    series_route(gm1_bridge, 1, sum_fb_12, 1, model);
    series_route(sum_fb_12, 1, gm2, 1, model);
    series_route(gm2, 1, gm2_bridge, 1, model);
    series_route(gm2_bridge, 1, sum_fb_23, 1, model);
    series_route(sum_fb_23, 1, gm3, 1, model);
    series_route(gm3, 1, gm3_bridge, 1, model);
    series_route(gm3_bridge, 1, sum_fb_23, 2, model);
    series_route(gm3_bridge, 1, sum_fb_12, 2, model);
    series_route(gm3_bridge, 1, out_sink, 1, model);

    H = connect_route({gm1, gm1_bridge, sum_fb_12, gm2, gm2_bridge, sum_fb_23, gm3, gm3_bridge}, ...
        gm1, 1, gm3_bridge, 1);
    save_system(model, fullfile(repo_root, "models", model + ".slx"));

    result = local_collect_result("Design 4: nested shunt-shunt around Gm chain", model, H);
end

function result = local_collect_result(label, model, H)
    result = local_empty_result();
    result.label = label;
    result.model = model;
    result.H = H;
    result.dc_gain_db = local_safe_dcgain_db(H);
    result.gbw_hz = local_safe_gbw(H);
    result.poles_hz = local_safe_poles_hz(H);
end

function out = local_empty_result()
    out = struct( ...
        'label', "", ...
        'model', "", ...
        'H', tf(1), ...
        'dc_gain_db', NaN, ...
        'gbw_hz', NaN, ...
        'poles_hz', [], ...
        'mag_db', [], ...
        'phase_deg', []);
end

function local_open_clean_model(model)
    try
        open_system(new_system(model));
    catch
        close_system(model, 0);
        open_system(new_system(model));
    end
end

function gain_db = local_safe_dcgain_db(sys_tf)
    try
        gain_db = 20 * log10(abs(dcgain(sys_tf)));
    catch
        gain_db = NaN;
    end
end

function gbw = local_safe_gbw(sys_tf)
    try
        gbw = getGainCrossover(sys_tf, 1) / 2 / pi;
    catch
        gbw = NaN;
    end
end

function poles_hz = local_safe_poles_hz(sys_tf)
    try
        poles_hz = sort(abs(pole(sys_tf)) / (2 * pi));
    catch
        poles_hz = [];
    end
end

function local_apply_log_freq_axis(ax, freq_hz)
    set(ax, 'XScale', 'log');
    xlim(ax, [min(freq_hz), max(freq_hz)]);

    decade_start = floor(log10(min(freq_hz)));
    decade_stop = ceil(log10(max(freq_hz)));
    xticks(ax, 10 .^ (decade_start:decade_stop));
    ax.XAxis.Exponent = 0;
end
