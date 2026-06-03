%% Test SCOTAEquivalent against the Miller OTA family
% This experiment reuses the four active Miller OTA family transfer
% functions as switched-capacitor OTA specs in two forms:
%   1) explicit struct with tf_ota
%   2) SCOTAEquivalent wrapping the same transfer function
%
% The goal is to verify that the abstraction preserves the sampled-data
% behavior seen by SCFBSumClass and SCMdacClass even for the more complex
% multi-stage OTA families.

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

warning('off', 'all');
warning('on', 'SoftCells:general');

%% OTA FAMILY PARAMETERS
ota_params = struct();
ota_params.amplitude = 0.9;
ota_params.Fin = 10e3;
ota_params.VCM = 0.9;
ota_params.CL = 1e-12;

ota_params.GBW = 50e6;
ota_params.Cc_outer = 1e-12;
ota_params.Cc_inner = 0.5e-12;

ota_params.Av_stage_min = 10;
ota_params.Av_final_min = 10;
ota_params.fnd_multiplier = 3;

ota_params.Gm_outer_min = ota_params.GBW * 2 * pi * ota_params.Cc_outer;
ota_params.Gm_inner_min = ota_params.GBW * 2 * pi * ota_params.Cc_inner;
ota_params.K_outer = 1 / ota_params.Cc_outer;
ota_params.K_inner = 1 / ota_params.Cc_inner;

%% SC TEST PARAMETERS
sc_params = struct();
sc_params.Fs = 10e6;
sc_params.N_samples = 20;
sc_params.vcm = 0.0;
sc_params.reset_feedback_each_phi1 = true;

sc_params.sha.Cs = 1e-12;
sc_params.sha.Cf = 2e-12;
sc_params.sha.CL = 1.8e-12;
sc_params.sha.vin_samples = linspace(0.10, 0.80, sc_params.N_samples);
sc_params.sha.input_signs = 1;
sc_params.sha.sampling_topology = "bottom_plate";

sc_params.mdac.nbits = 2;
sc_params.mdac.unit_cap = 1e-12;
sc_params.mdac.sample_caps = SCMdacClass.binary_weighted_caps(sc_params.mdac.nbits, sc_params.mdac.unit_cap);
sc_params.mdac.Cf = sum(sc_params.mdac.sample_caps) / 2;
sc_params.mdac.CL = 1.8e-12;
sc_params.mdac.Cpar_in = 0;
sc_params.mdac.vrefp = 0.5;
sc_params.mdac.vrefn = -0.5;
sc_params.mdac.vin_samples = linspace(-0.30, 0.75, sc_params.N_samples);
sc_params.mdac.code_samples = mod(0:(sc_params.N_samples - 1), 2^sc_params.mdac.nbits);
sc_params.mdac.initial_sampled_input = sc_params.vcm;

phi1 = ClockPhaseClass("phi1_sc_miller_eq", sc_params.Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2_sc_miller_eq", sc_params.Fs, 0.45, 0.50, 0.05);

dump_dir = fullfile(repo_root, "dump", "sc_miller_ota_equivalent_experiment");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

family_results = repmat(local_empty_family_result(), 1, 4);
family_results(1) = local_build_two_stage_gm_integ(ota_params);
family_results(2) = local_build_two_stage_shunt_gm(ota_params);
family_results(3) = local_build_three_stage_shunt_gm_integ(ota_params);
family_results(4) = local_build_three_stage_nested_shunt_gm(ota_params);

freq_hz = logspace(1, 9, 800);
freq_rad = 2 * pi * freq_hz;

summary_rows = strings(numel(family_results), 1);
summary_table = table('Size', [numel(family_results) 14], ...
    'VariableTypes', {'string', 'string', 'double', 'double', 'double', 'double', ...
                      'double', 'double', 'double', 'double', 'double', 'double', ...
                      'double', 'double'}, ...
    'VariableNames', {'design_id', 'label', 'dc_gain_db', 'gbw_hz', ...
                      'max_mag_err_db', 'max_phase_err_deg', ...
                      'sha_alpha_explicit', 'sha_alpha_equivalent', ...
                      'sha_max_err_v', 'sha_rms_err_v', ...
                      'mdac_alpha_explicit', 'mdac_alpha_equivalent', ...
                      'mdac_max_err_v', 'mdac_rms_err_v'});

for idx = 1:numel(family_results)
    family_result = family_results(idx);
    [explicit_spec, ota_eq] = local_build_ota_specs(family_result, sc_params.vcm);

    [mag_explicit, phase_explicit] = bode(explicit_spec.tf_ota, freq_rad);
    [mag_equivalent, phase_equivalent] = bode(ota_eq.get_tf(), freq_rad);

    mag_explicit_db = 20 * log10(abs(squeeze(mag_explicit)));
    mag_equivalent_db = 20 * log10(abs(squeeze(mag_equivalent)));
    phase_explicit_deg = squeeze(phase_explicit);
    phase_equivalent_deg = squeeze(phase_equivalent);

    mag_err_db = mag_equivalent_db - mag_explicit_db;
    phase_err_deg = phase_equivalent_deg - phase_explicit_deg;

    sha_cmp = local_compare_sha(family_result.slug, explicit_spec, ota_eq, phi1, phi2, sc_params);
    mdac_cmp = local_compare_mdac(family_result.slug, explicit_spec, ota_eq, phi1, phi2, sc_params);

    summary_table.design_id(idx) = family_result.slug;
    summary_table.label(idx) = family_result.label;
    summary_table.dc_gain_db(idx) = local_safe_dcgain_db(family_result.H);
    summary_table.gbw_hz(idx) = local_safe_gbw(family_result.H);
    summary_table.max_mag_err_db(idx) = max(abs(mag_err_db));
    summary_table.max_phase_err_deg(idx) = max(abs(phase_err_deg));
    summary_table.sha_alpha_explicit(idx) = sha_cmp.alpha_explicit;
    summary_table.sha_alpha_equivalent(idx) = sha_cmp.alpha_equivalent;
    summary_table.sha_max_err_v(idx) = max(abs(sha_cmp.error));
    summary_table.sha_rms_err_v(idx) = sqrt(mean(sha_cmp.error .^ 2));
    summary_table.mdac_alpha_explicit(idx) = mdac_cmp.alpha_explicit;
    summary_table.mdac_alpha_equivalent(idx) = mdac_cmp.alpha_equivalent;
    summary_table.mdac_max_err_v(idx) = max(abs(mdac_cmp.error));
    summary_table.mdac_rms_err_v(idx) = sqrt(mean(mdac_cmp.error .^ 2));

    summary_rows(idx) = sprintf([ ...
        '%s:\n' ...
        '  DC gain            = %sdB\n' ...
        '  GBW                = %sHz\n' ...
        '  Max |mag error|    = %sdB\n' ...
        '  Max |phase error|  = %sdeg\n' ...
        '  SHA max |error|    = %sV\n' ...
        '  MDAC max |error|   = %sV\n'], ...
        family_result.label, ...
        num2spectre(summary_table.dc_gain_db(idx)), ...
        num2spectre(summary_table.gbw_hz(idx)), ...
        num2spectre(summary_table.max_mag_err_db(idx)), ...
        num2spectre(summary_table.max_phase_err_deg(idx)), ...
        num2spectre(summary_table.sha_max_err_v(idx)), ...
        num2spectre(summary_table.mdac_max_err_v(idx)));

    local_write_frequency_csv(dump_dir, family_result.slug, freq_hz, ...
        mag_explicit_db, phase_explicit_deg, mag_equivalent_db, phase_equivalent_deg);
    local_write_sc_csv(dump_dir, family_result.slug + "_sha", ...
        sha_cmp.sample_index, sha_cmp.explicit, sha_cmp.equivalent, sha_cmp.error);
    local_write_sc_csv(dump_dir, family_result.slug + "_mdac", ...
        mdac_cmp.sample_index, mdac_cmp.explicit, mdac_cmp.equivalent, mdac_cmp.error);
end

writetable(summary_table, fullfile(dump_dir, "sc_miller_ota_equivalent_summary.csv"));
local_plot_summary(dump_dir, family_results, summary_table, freq_hz);

fprintf("SCOTAEquivalent Miller family comparison summary:\n\n");
fprintf("%s\n", strjoin(summary_rows, newline));
fprintf("Saved summary table : %s\n", fullfile(dump_dir, "sc_miller_ota_equivalent_summary.csv"));
fprintf("Saved summary plot  : %s\n", fullfile(dump_dir, "sc_miller_ota_equivalent_summary.png"));

function result = local_build_two_stage_gm_integ(params)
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
    close_system(model, 0);

    result = local_collect_family_result("two_stage_gm_integ", ...
        "Design 1: Gm + integIVz", model, H);
end

function result = local_build_two_stage_shunt_gm(params)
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
    close_system(model, 0);

    result = local_collect_family_result("two_stage_shunt_gm", ...
        "Design 2: Gm + shunt-shunt + Gm", model, H);
end

function result = local_build_three_stage_shunt_gm_integ(params)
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
    close_system(model, 0);

    result = local_collect_family_result("three_stage_shunt_gm_integ", ...
        "Design 3: Gm + shunt-shunt + Gm + integIVz", model, H);
end

function result = local_build_three_stage_nested_shunt_gm(params)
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
    close_system(model, 0);

    result = local_collect_family_result("three_stage_nested_shunt_gm", ...
        "Design 4: nested shunt-shunt around Gm chain", model, H);
end

function result = local_collect_family_result(slug, label, model, H)
    result = local_empty_family_result();
    result.slug = slug;
    result.label = label;
    result.model = model;
    result.H = H;
end

function result = local_empty_family_result()
    result = struct( ...
        'slug', "", ...
        'label', "", ...
        'model', "", ...
        'H', tf(1));
end

function [explicit_spec, ota_eq] = local_build_ota_specs(family_result, vocm)
    chart = struct( ...
        'topology', family_result.label, ...
        'source_model', family_result.model, ...
        'sc_test_wrapper', "SCOTAEquivalent.from_tf");

    explicit_spec = struct( ...
        'topology', family_result.label + " explicit tf", ...
        'tf_ota', minreal(family_result.H, 1e-9), ...
        'ota_dc_gain', dcgain(family_result.H), ...
        'source_model', family_result.model);

    ota_eq = SCOTAEquivalent.from_tf( ...
        family_result.slug + "_eq", ...
        family_result.H, ...
        vocm, ...
        family_result.label + " equivalent", ...
        {}, ...
        chart);
end

function cmp = local_compare_sha(tag, explicit_spec, ota_eq, phi1, phi2, sc_params)
    sha_explicit = SCFBSumClass("sha_explicit_" + tag, explicit_spec, ...
        sc_params.sha.Cs, sc_params.sha.Cf, sc_params.sha.CL, phi1, phi2, ...
        sc_params.vcm, sc_params.reset_feedback_each_phi1, "", "event", "tf", ...
        sc_params.sha.input_signs, sc_params.sha.sampling_topology);
    sha_equivalent = SCFBSumClass("sha_equivalent_" + tag, ota_eq, ...
        sc_params.sha.Cs, sc_params.sha.Cf, sc_params.sha.CL, phi1, phi2, ...
        sc_params.vcm, sc_params.reset_feedback_each_phi1, "", "event", "tf", ...
        sc_params.sha.input_signs, sc_params.sha.sampling_topology);

    cmp = local_compare_sc_sequence( ...
        sc_params.sha.vin_samples, ...
        @(vin, vprev, obj) obj.predict_phi2_output(vin, vprev), ...
        sha_explicit, ...
        sha_equivalent, ...
        "sha");
end

function cmp = local_compare_mdac(tag, explicit_spec, ota_eq, phi1, phi2, sc_params)
    mdac_explicit = SCMdacClass("mdac_explicit_" + tag, explicit_spec, ...
        sc_params.mdac.sample_caps, sc_params.mdac.Cf, sc_params.mdac.CL, ...
        phi1, phi2, sc_params.mdac.vrefp, sc_params.mdac.vrefn, sc_params.vcm, ...
        sc_params.mdac.Cpar_in, sc_params.mdac.initial_sampled_input, "", ...
        "event", "tf", sc_params.reset_feedback_each_phi1);
    mdac_equivalent = SCMdacClass("mdac_equivalent_" + tag, ota_eq, ...
        sc_params.mdac.sample_caps, sc_params.mdac.Cf, sc_params.mdac.CL, ...
        phi1, phi2, sc_params.mdac.vrefp, sc_params.mdac.vrefn, sc_params.vcm, ...
        sc_params.mdac.Cpar_in, sc_params.mdac.initial_sampled_input, "", ...
        "event", "tf", sc_params.reset_feedback_each_phi1);

    cmp = local_compare_sc_sequence_mdac( ...
        sc_params.mdac.vin_samples, ...
        sc_params.mdac.code_samples, ...
        mdac_explicit, ...
        mdac_equivalent);
end

function cmp = local_compare_sc_sequence(vin_samples, predict_fn, explicit_obj, equivalent_obj, kind)
    explicit_out = zeros(size(vin_samples));
    equivalent_out = zeros(size(vin_samples));
    vprev_explicit = explicit_obj.vcm;
    vprev_equivalent = equivalent_obj.vcm;

    for sample_idx = 1:numel(vin_samples)
        vin = vin_samples(sample_idx);
        explicit_out(sample_idx) = predict_fn(vin, vprev_explicit, explicit_obj);
        equivalent_out(sample_idx) = predict_fn(vin, vprev_equivalent, equivalent_obj);
        vprev_explicit = explicit_out(sample_idx);
        vprev_equivalent = equivalent_out(sample_idx);
    end

    cmp = struct();
    cmp.kind = kind;
    cmp.sample_index = (1:numel(vin_samples)).';
    cmp.explicit = explicit_out(:);
    cmp.equivalent = equivalent_out(:);
    cmp.error = cmp.equivalent - cmp.explicit;
    cmp.alpha_explicit = explicit_obj.estimate_phi2_settling_alpha();
    cmp.alpha_equivalent = equivalent_obj.estimate_phi2_settling_alpha();
end

function cmp = local_compare_sc_sequence_mdac(vin_samples, code_samples, explicit_obj, equivalent_obj)
    explicit_out = zeros(size(vin_samples));
    equivalent_out = zeros(size(vin_samples));
    vprev_explicit = explicit_obj.vcm;
    vprev_equivalent = equivalent_obj.vcm;

    for sample_idx = 1:numel(vin_samples)
        vin = vin_samples(sample_idx);
        code = code_samples(sample_idx);
        explicit_out(sample_idx) = explicit_obj.predict_phi2_output(vin, code, vprev_explicit);
        equivalent_out(sample_idx) = equivalent_obj.predict_phi2_output(vin, code, vprev_equivalent);
        vprev_explicit = explicit_out(sample_idx);
        vprev_equivalent = equivalent_out(sample_idx);
    end

    cmp = struct();
    cmp.kind = "mdac";
    cmp.sample_index = (1:numel(vin_samples)).';
    cmp.explicit = explicit_out(:);
    cmp.equivalent = equivalent_out(:);
    cmp.error = cmp.equivalent - cmp.explicit;
    cmp.alpha_explicit = explicit_obj.estimate_phi2_settling_alpha();
    cmp.alpha_equivalent = equivalent_obj.estimate_phi2_settling_alpha();
end

function local_write_frequency_csv(dump_dir, tag, freq_hz, mag_explicit_db, phase_explicit_deg, mag_equivalent_db, phase_equivalent_deg)
    data = [ ...
        freq_hz(:), ...
        mag_explicit_db(:), phase_explicit_deg(:), ...
        mag_equivalent_db(:), phase_equivalent_deg(:), ...
        (mag_equivalent_db(:) - mag_explicit_db(:)), ...
        (phase_equivalent_deg(:) - phase_explicit_deg(:))];

    header = {'freq_hz', 'mag_explicit_db', 'phase_explicit_deg', ...
              'mag_equivalent_db', 'phase_equivalent_deg', ...
              'mag_error_db', 'phase_error_deg'};
    writecell(header, fullfile(dump_dir, tag + "_frequency_compare.csv"));
    writematrix(data, fullfile(dump_dir, tag + "_frequency_compare.csv"), 'WriteMode', 'append');
end

function local_write_sc_csv(dump_dir, tag, sample_index, explicit_vals, equivalent_vals, err_vals)
    data = [sample_index(:), explicit_vals(:), equivalent_vals(:), err_vals(:)];
    header = {'sample_index', 'explicit_v', 'equivalent_v', 'error_v'};
    writecell(header, fullfile(dump_dir, tag + ".csv"));
    writematrix(data, fullfile(dump_dir, tag + ".csv"), 'WriteMode', 'append');
end

function local_plot_summary(dump_dir, family_results, summary_table, freq_hz)
    freq_rad = 2 * pi * freq_hz;
    fig = figure('Visible', 'on', 'Name', 'SCOTAEquivalent vs Miller OTA family');

    subplot(2, 2, 1);
    hold on;
    for idx = 1:numel(family_results)
        [explicit_spec, ota_eq] = local_build_ota_specs(family_results(idx), 0.0);
        [mag_explicit, ~] = bode(explicit_spec.tf_ota, freq_rad);
        [mag_equivalent, ~] = bode(ota_eq.get_tf(), freq_rad);
        mag_explicit_db = 20 * log10(abs(squeeze(mag_explicit)));
        mag_equivalent_db = 20 * log10(abs(squeeze(mag_equivalent)));
        semilogx(freq_hz, mag_equivalent_db - mag_explicit_db, 'LineWidth', 1.2);
    end
    grid on;
    xlabel('Frequency (Hz)');
    ylabel('Magnitude error (dB)');
    title('AC magnitude error');
    legend({family_results.label}, 'Location', 'best');

    subplot(2, 2, 2);
    hold on;
    for idx = 1:numel(family_results)
        [explicit_spec, ota_eq] = local_build_ota_specs(family_results(idx), 0.0);
        [~, phase_explicit] = bode(explicit_spec.tf_ota, freq_rad);
        [~, phase_equivalent] = bode(ota_eq.get_tf(), freq_rad);
        phase_explicit_deg = squeeze(phase_explicit);
        phase_equivalent_deg = squeeze(phase_equivalent);
        semilogx(freq_hz, phase_equivalent_deg - phase_explicit_deg, 'LineWidth', 1.2);
    end
    grid on;
    xlabel('Frequency (Hz)');
    ylabel('Phase error (deg)');
    title('AC phase error');
    legend({family_results.label}, 'Location', 'best');

    subplot(2, 2, 3);
    design_idx = 1:numel(family_results);
    bar(design_idx, [summary_table.sha_max_err_v, summary_table.mdac_max_err_v], 'grouped');
    grid on;
    xticks(design_idx);
    xticklabels(summary_table.design_id);
    xtickangle(20);
    ylabel('Max abs error (V)');
    title('SC output error by design');
    legend('SHA', 'MDAC', 'Location', 'best');

    subplot(2, 2, 4);
    bar(design_idx, [summary_table.max_mag_err_db, summary_table.max_phase_err_deg], 'grouped');
    grid on;
    xticks(design_idx);
    xticklabels(summary_table.design_id);
    xtickangle(20);
    ylabel('Max error');
    title('Worst-case AC error by design');
    legend('Magnitude (dB)', 'Phase (deg)', 'Location', 'best');

    drawnow;
    print(fig, fullfile(dump_dir, "sc_miller_ota_equivalent_summary.png"), '-dpng', '-r150');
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
