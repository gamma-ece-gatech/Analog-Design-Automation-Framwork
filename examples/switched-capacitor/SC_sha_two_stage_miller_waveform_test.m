%% SC SHA waveform-mode test with extracted two-stage Miller OTA
% This script extracts the OTA transfer function from the active
% two-stage Miller amplifier build script, wraps it in SCOTAEquivalent,
% and uses it as the core OTA for an SCFBSumClass sample-and-hold shell.
%
% The input is a constant 1 V sample. The script first shows the
% small-signal settling waveform, then enables slewing using the extracted
% two-stage Miller sizing data with SR = 2*ID/Cc.
%
% The script also compares:
%   1) the current waveform-mode analytical surrogate
%   2) the actual closed-loop phi2 step response implied by get_phi2_closedloop_tf()

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
vin_dc = 1.0;
vcm = 0.0;
Cs = 1e-12;
Cf = 2e-12;
CL = 1.8e-12;
reset_feedback_each_phi1 = true;
sampling_topology = "bottom_plate";
num_points_per_phase = 500;
vout_prev = vcm;

phi1 = ClockPhaseClass("phi1_sha_waveform", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2_sha_waveform", Fs, 0.45, 0.50, 0.05);

dump_dir = fullfile(repo_root, "dump", "sc_sha_two_stage_miller_waveform_test");
if ~isfolder(dump_dir)
    mkdir(dump_dir);
end

%% EXTRACT OTA FROM THE TWO-STAGE BUILD SCRIPT
ota_eq = SCOTAEquivalent.from_script( ...
    fullfile(repo_root, "Amplifier_two_stage_sample_script.m"), ...
    'Name', 'two_stage_miller_sha_eq', ...
    'ExecutionMode', 'prefix_until_marker', ...
    'StopAtMarkers', "%% NETLIST GENERATION", ...
    'TfVariable', 'H', ...
    'Description', "Two-stage Miller OTA extracted for SHA waveform test", ...
    'Vocm', vcm);

%% DERIVE SLEWING DATA FROM THE EXTRACTED TWO-STAGE BUILD
gm_stage = [];
miller_stage = [];
for idx = 1:numel(ota_eq.source_blocks)
    block = ota_eq.source_blocks{idx};
    if ~isprop(block, 'chart') || ~isstruct(block.chart)
        continue
    end
    if isa(block, 'GmClass') && isfield(block.chart, 'ID') && isfield(block.chart, 'Gm')
        gm_stage = block;
    end
    if isa(block, 'integIVzClass') && isfield(block.chart, 'ID') && isfield(block.chart, 'Cc')
        miller_stage = block;
    end
end

assert(~isempty(gm_stage), 'Could not locate the input Gm stage for slew extraction.');
assert(~isempty(miller_stage), 'Could not locate the Miller stage for slew extraction.');

gm_input = gm_stage.chart.Gm;
id_input = gm_stage.chart.ID;
miller_id = miller_stage.chart.ID;
miller_cc = miller_stage.chart.Cc;
slew_rate = 2 * id_input / miller_cc;
slew_boundary = 2 * id_input / gm_input;

ota_eq.chart.gm = gm_input;
ota_eq.chart.ID = id_input;
ota_eq.chart.Cc = miller_cc;
ota_eq.chart.Iout = 2 * id_input;
ota_eq.chart.slew_rate = slew_rate;
ota_eq.chart.slew_boundary = slew_boundary;

%% BUILD SHA IN WAVEFORM MODE
sha = SCFBSumClass("sha_two_stage_waveform", ota_eq, Cs, Cf, CL, ...
    phi1, phi2, vcm, reset_feedback_each_phi1, "", "waveform", "tf", 1, sampling_topology);
sha.set_include_slew_effects(false);

sha_slew = SCFBSumClass("sha_two_stage_waveform_slew", ota_eq, Cs, Cf, CL, ...
    phi1, phi2, vcm, reset_feedback_each_phi1, "", "waveform", "tf", 1, sampling_topology);
sha_slew.set_include_slew_effects(true);

phi2_waveform = sha.predict_phi2_waveform(vin_dc, vout_prev, num_points_per_phase);
cycle_waveform = sha.predict_cycle_waveform(vin_dc, vout_prev, num_points_per_phase);
phi2_waveform_slew = sha_slew.predict_phi2_waveform(vin_dc, vout_prev, num_points_per_phase);
cycle_waveform_slew = sha_slew.predict_cycle_waveform(vin_dc, vout_prev, num_points_per_phase);

phi2_target = sha.predict_phi2_target_output(vin_dc, vout_prev);
phi2_final = sha.predict_phi2_output(vin_dc, vout_prev);
phi2_final_slew = sha_slew.predict_phi2_output(vin_dc, vout_prev);
phi2_tau = sha.estimate_phi2_settling_tau();
phi2_alpha = sha.estimate_phi2_settling_alpha();
phi2_vstart = phi2_waveform.vstart;

cl_tf = sha.get_phi2_closedloop_tf();
dc_cl = dcgain(cl_tf);
normalized_cl_tf = minreal(cl_tf / dc_cl, 1e-9);
y_step = squeeze(step(normalized_cl_tf, phi2_waveform.t(:)));
phi2_tf_vout = phi2_vstart + (phi2_target - phi2_vstart) * y_step(:).';
phi2_waveform_err = phi2_waveform.vout - phi2_tf_vout;

freq_hz = logspace(3, 9, 800);
freq_rad = 2 * pi * freq_hz;
[mag_cl, phase_cl] = bode(cl_tf, freq_rad);
[mag_norm_cl, phase_norm_cl] = bode(normalized_cl_tf, freq_rad);
mag_cl = squeeze(mag_cl);
phase_cl = squeeze(phase_cl);
mag_norm_cl = squeeze(mag_norm_cl);
phase_norm_cl = squeeze(phase_norm_cl);
mag_cl_db = 20 * log10(abs(mag_cl));
mag_norm_cl_db = 20 * log10(abs(mag_norm_cl));

cycle_tf_vout = [ ...
    cycle_waveform.phi1_value * ones(1, num_points_per_phase + 1), ...
    phi2_tf_vout(2:end)];
cycle_err_vout = cycle_waveform.vout - cycle_tf_vout;
cycle_slew_delta_vout = cycle_waveform_slew.vout - cycle_waveform.vout;

max_abs_err_v = max(abs(phi2_waveform_err));
rms_err_v = sqrt(mean(phi2_waveform_err .^ 2));
max_slew_delta_v = max(abs(cycle_slew_delta_vout));

%% EXPORT DATA
waveform_csv = fullfile(dump_dir, "sc_sha_two_stage_miller_waveform.csv");
writematrix([ ...
    cycle_waveform.t(:), ...
    cycle_waveform.vout(:), ...
    cycle_waveform_slew.vout(:), ...
    cycle_tf_vout(:), ...
    cycle_err_vout(:), ...
    cycle_slew_delta_vout(:)], waveform_csv);

settling_tf_csv = fullfile(dump_dir, "sc_sha_two_stage_miller_settling_tf.csv");
writematrix([ ...
    freq_hz(:), ...
    mag_cl_db(:), ...
    phase_cl(:), ...
    mag_norm_cl_db(:), ...
    phase_norm_cl(:)], settling_tf_csv);

%% PLOT
fig = figure('Visible', 'on', 'Name', 'SC SHA waveform with extracted two-stage Miller OTA');
subplot(3, 1, 1);
plot(cycle_waveform.t, cycle_waveform.vout, 'LineWidth', 1.5);
hold on;
plot(cycle_waveform.t, cycle_tf_vout, '--', 'LineWidth', 1.3);
yline(vin_dc, '--', 'Input sample', 'LineWidth', 1.0);
yline(phi2_target, '-.', 'Phi2 target', 'LineWidth', 1.0);
xline(cycle_waveform.phi1_duration, ':', 'phi1 -> phi2', 'LineWidth', 1.0);
grid on;
ylabel('Output voltage (V)');
title('SC SHA waveform-mode surrogate vs actual closed-loop TF step response');
legend('Waveform mode', 'Closed-loop TF step', 'Input sample', 'Phi2 target', 'phi1 / phi2 boundary', 'Location', 'best');
hold off;

subplot(3, 1, 2);
plot(cycle_waveform.t, cycle_waveform.vout, 'LineWidth', 1.5);
hold on;
plot(cycle_waveform_slew.t, cycle_waveform_slew.vout, '--', 'LineWidth', 1.5);
yline(vin_dc, '--', 'Input sample', 'LineWidth', 1.0);
yline(phi2_target, '-.', 'Phi2 target', 'LineWidth', 1.0);
xline(cycle_waveform.phi1_duration, ':', 'phi1 -> phi2', 'LineWidth', 1.0);
grid on;
ylabel('Output voltage (V)');
title('No slewing versus extracted Miller slewing');
legend('No slewing', 'Slewing enabled', 'Input sample', 'Phi2 target', 'phi1 / phi2 boundary', 'Location', 'best');
hold off;

subplot(3, 1, 3);
plot(cycle_waveform_slew.t, cycle_slew_delta_vout, 'LineWidth', 1.3);
hold on;
plot(cycle_waveform.t, cycle_err_vout, 'LineWidth', 1.3);
grid on;
xlabel('Time (s)');
ylabel('Voltage error (V)');
title('Slew delta and no-slew TF error');
legend('Slewing minus no slewing', 'No-slew waveform minus TF step', 'Location', 'best');

plot_path = fullfile(dump_dir, "sc_sha_two_stage_miller_waveform.png");
print(fig, plot_path, '-dpng', '-r150');

tf_fig = figure('Visible', 'on', 'Name', 'SC SHA phi2 settling transfer function');
subplot(2, 1, 1);
semilogx(freq_hz, mag_cl_db, 'LineWidth', 1.4);
hold on;
semilogx(freq_hz, mag_norm_cl_db, '--', 'LineWidth', 1.4);
grid on;
ylabel('Magnitude (dB)');
title('Phi2 closed-loop settling transfer function');
legend('Closed-loop TF', 'Normalized settling TF', 'Location', 'best');
hold off;

subplot(2, 1, 2);
semilogx(freq_hz, phase_cl, 'LineWidth', 1.4);
hold on;
semilogx(freq_hz, phase_norm_cl, '--', 'LineWidth', 1.4);
grid on;
xlabel('Frequency (Hz)');
ylabel('Phase (deg)');
title('Phi2 settling transfer-function phase');
legend('Closed-loop TF', 'Normalized settling TF', 'Location', 'best');
hold off;

settling_tf_plot_path = fullfile(dump_dir, "sc_sha_two_stage_miller_settling_tf.png");
print(tf_fig, settling_tf_plot_path, '-dpng', '-r150');

fprintf("Saved waveform plot : %s\n", plot_path);
fprintf("Saved waveform data : %s\n", waveform_csv);
fprintf("Saved settling TF plot : %s\n", settling_tf_plot_path);
fprintf("Saved settling TF data : %s\n", settling_tf_csv);
fprintf("Extracted OTA source: %s\n", ota_eq.chart.script_source);
fprintf("Extraction mode     : %s\n", ota_eq.chart.script_execution_mode);
fprintf("Selection reference : %s\n", ota_eq.chart.script_selection_reference);
fprintf("SHA closed-loop gain = %0.6f V/V\n", sha.get_closed_loop_gain());
fprintf("OTA DC gain          = %0.6f V/V\n", sha.get_ota_dc_gain());
fprintf("Input-stage gm       = %0.6e S\n", gm_input);
fprintf("Input-stage ID       = %0.6e A\n", id_input);
fprintf("Miller-stage ID      = %0.6e A\n", miller_id);
fprintf("Miller Cc            = %0.6e F\n", miller_cc);
fprintf("Slew boundary        = %0.6f V\n", slew_boundary);
fprintf("Slew rate (2*IDin/Cc)= %0.6e V/s\n", slew_rate);
fprintf("Phi2 settling tau    = %0.3e s\n", phi2_tau);
fprintf("Phi2 settling alpha  = %0.6f\n", phi2_alpha);
fprintf("Phi2 target output   = %0.6f V\n", phi2_target);
fprintf("Phi2 final output    = %0.6f V\n", phi2_final);
fprintf("Phi2 final output w/ slew = %0.6f V\n", phi2_final_slew);
fprintf("Waveform mode        = %s\n", phi2_waveform.mode);
fprintf("Waveform mode w/ slew= %s\n", phi2_waveform_slew.mode);
fprintf("Closed-loop TF DC gain = %0.6f V/V\n", dc_cl);
fprintf("Max |waveform - tf|    = %0.6e V\n", max_abs_err_v);
fprintf("RMS |waveform - tf|    = %0.6e V\n", rms_err_v);
fprintf("Max |slew - no slew|   = %0.6e V\n", max_slew_delta_v);
