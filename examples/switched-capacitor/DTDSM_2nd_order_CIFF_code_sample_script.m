%% Code-only DT second-order CIFF DSM simulation
% Simulate the same CIFF loop as DTDSM_2nd_order_CIFF_sample_script
% entirely in MATLAB. No Simulink model is created or executed.

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
Fs = 10e6;
N_cycles = 1024;
nbits = 4;
quantizer_initial_code = 2^(nbits - 1);
unit_cap = 1e-12;
vcm = 0.0;
vrefp = 0.5;
vrefn = -0.5;
fin = Fs * 11 / 1024;
vin_amp = 0.18;
vin_offset = vcm;

int1_sample_caps = SCMdacClass.binary_weighted_caps(nbits, unit_cap);
int1_Cf = sum(int1_sample_caps);
int2_Cs = unit_cap;
int2_Cf = unit_cap;
sum_Cs = [unit_cap unit_cap];
sum_Cf = unit_cap;

integ_ota_gm = 10e-3;
integ_ota_rout = 1e9;
sum_ota_gm = 10e-3;
sum_ota_rout = 1e9;

phi1 = ClockPhaseClass("phi1_code", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2_code", Fs, 0.45, 0.50, 0.05);
Ts = phi1.get_period();
pts_per_cycle = 400;
dt_waveform = Ts / pts_per_cycle;
local_time = (0:(pts_per_cycle - 1)).' * dt_waveform;
phi1_end = phi1.get_track_time();
phi2_start = phi2.phase_offset * Ts;
phi2_end = phi2_start + phi2.get_track_time();

%% BUILD CODE-ONLY SOFT-CELL OBJECTS
% Empty model paths keep every object in analytical MATLAB mode.
int1_ota = IdealGmClass("ota_int1_code", integ_ota_gm, integ_ota_rout, 0, "");
int2_ota = IdealGmClass("ota_int2_code", integ_ota_gm, integ_ota_rout, 0, "");
sum_ota = IdealGmClass("ota_sum_code", sum_ota_gm, sum_ota_rout, 0, "");

int1 = SCMdacClass("int1_code", int1_ota, int1_sample_caps, int1_Cf, 0, ...
    phi1, phi2, vrefp, vrefn, vcm, 0, vcm, "", "waveform", "tf", false);

% The SCFBSum phase names are local to each block. Integrator 2 and the
% CIFF summer sample during physical phi2 and transfer during physical phi1.
int2 = SCFBSumClass("int2_code", int2_ota, int2_Cs, int2_Cf, 0, ...
    phi2, phi1, vcm, false, "", "waveform", "tf", 1, ...
    "bottom_plate", "delayed");

sumff = SCFBSumClass("sumff_code", sum_ota, sum_Cs, sum_Cf, 0, ...
    phi2, phi1, vcm, true, "", "waveform", "tf", [1 -1], ...
    "bottom_plate", ["delayed" "non_delayed"]);

adc1 = IdealQuantizerClass("adc1_code", nbits, phi1, vrefp, vrefn, ...
    quantizer_initial_code, "", "event");

% Reproduce the loading inferred by series_route and the Mux-fed summer
% branch contributions in the Simulink implementation.
int1.set_downstream_sampling_load_contribution("int2_cs", sum(int2.Cs));
int1.set_downstream_sampling_load_contribution("sumff_delayed_cs", sumff.Cs(1));
int2.set_downstream_sampling_load_contribution("sumff_live_cs", sumff.Cs(2));

%% PHASE-ORDERED SIMULATION
sample_number = (0:(N_cycles - 1)).';
sample_time = sample_number * Ts + phi1.get_track_time();
vin_sampled = vin_offset + vin_amp * sin(2 * pi * fin * sample_time);

int1_output = zeros(N_cycles, 1);
int2_output = zeros(N_cycles, 1);
summer_output = zeros(N_cycles, 1);
quantizer_code = zeros(N_cycles, 1);
feedback_code = zeros(N_cycles, 1);

waveform_time = (0:(N_cycles * pts_per_cycle)).' * dt_waveform;
vin_waveform = vin_offset + vin_amp * sin(2 * pi * fin * waveform_time);
int1_waveform = zeros(size(waveform_time));
int2_waveform = zeros(size(waveform_time));
summer_waveform = zeros(size(waveform_time));
code_waveform = zeros(size(waveform_time));
phi1_waveform = zeros(size(waveform_time));
phi2_waveform = zeros(size(waveform_time));

int1_state = vcm;
int2_state = vcm;
int1_phi2_sample = vcm;
code_state = quantizer_initial_code;

for k = 1:N_cycles
    int1_prev = int1_state;
    int2_prev = int2_state;
    code_prev = code_state;
    int1_sample_for_phi1 = int1_phi2_sample;

    % Physical phi1: int2 transfers the int1 value sampled in the previous
    % physical phi2. The summer then combines that delayed int1 value with
    % the live int2 output, and the quantizer fires at phi1 falling.
    int2_state = int2.predict_phi2_output(int1_sample_for_phi1, int2_state);
    sum_input = struct( ...
        'phi1_sampled', [int1_sample_for_phi1 vcm], ...
        'phi2_live', [vcm int2_state]);
    sum_state = sumff.predict_phi2_output(sum_input, vcm);
    code_state = adc1.predict_code(sum_state);

    % Physical phi2: int1 transfers the input sampled at phi1 falling while
    % applying the new DAC code. Its settled result is sampled by int2 and
    % the delayed CIFF path for the next cycle.
    int1_state = int1.predict_phi2_output(vin_sampled(k), code_state, int1_state);
    int1_phi2_sample = int1_state;

    % Build dense within-phase traces without changing the phase-end state
    % scheduler above. These APIs use the true normalized closed-loop TF
    % step profile selected by settling_method="tf".
    int2_phase = int2.predict_phi2_waveform(int1_sample_for_phi1, ...
        int2_prev, pts_per_cycle);
    sum_phase = sumff.predict_phi2_waveform(sum_input, vcm, pts_per_cycle);
    int1_phase = int1.predict_phi2_waveform(vin_sampled(k), code_state, ...
        int1_prev, pts_per_cycle);

    cycle_idx = (k - 1) * pts_per_cycle + (1:pts_per_cycle);
    phi1_active = local_time < phi1_end;
    phi2_active = (local_time >= phi2_start) & (local_time < phi2_end);

    int1_cycle = int1_prev * ones(pts_per_cycle, 1);
    int1_cycle(phi2_active) = interp1(int1_phase.t(:), int1_phase.vout(:), ...
        local_time(phi2_active) - phi2_start, 'linear');
    int1_cycle(local_time >= phi2_end) = int1_state;

    int2_cycle = int2_state * ones(pts_per_cycle, 1);
    int2_cycle(phi1_active) = interp1(int2_phase.t(:), int2_phase.vout(:), ...
        local_time(phi1_active), 'linear');

    sum_cycle = vcm * ones(pts_per_cycle, 1);
    sum_cycle(phi1_active) = interp1(sum_phase.t(:), sum_phase.vout(:), ...
        local_time(phi1_active), 'linear');
    sum_cycle((local_time >= phi1_end) & (local_time < phi2_start)) = sum_state;

    code_cycle = code_prev * ones(pts_per_cycle, 1);
    code_cycle(local_time >= phi1_end) = code_state;

    int1_waveform(cycle_idx) = int1_cycle;
    int2_waveform(cycle_idx) = int2_cycle;
    summer_waveform(cycle_idx) = sum_cycle;
    code_waveform(cycle_idx) = code_cycle;
    phi1_waveform(cycle_idx) = double(phi1_active);
    phi2_waveform(cycle_idx) = double(phi2_active);

    int1_output(k) = int1_state;
    int2_output(k) = int2_state;
    summer_output(k) = sum_state;
    quantizer_code(k) = code_state;
    feedback_code(k) = code_state;
end

int1_waveform(end) = int1_state;
int2_waveform(end) = int2_state;
summer_waveform(end) = vcm;
code_waveform(end) = code_state;

sampled_code_centered = quantizer_code - mean(quantizer_code);

results = struct( ...
    'Fs', Fs, ...
    'fin', fin, ...
    'sample_number', sample_number, ...
    'sample_time', sample_time, ...
    'vin_sampled', vin_sampled, ...
    'int1_output', int1_output, ...
    'int2_output', int2_output, ...
    'summer_output', summer_output, ...
    'quantizer_code', quantizer_code, ...
    'feedback_code', feedback_code, ...
    'waveform_time', waveform_time, ...
    'vin_waveform', vin_waveform, ...
    'int1_waveform', int1_waveform, ...
    'int2_waveform', int2_waveform, ...
    'summer_waveform', summer_waveform, ...
    'code_waveform', code_waveform, ...
    'phi1_waveform', phi1_waveform, ...
    'phi2_waveform', phi2_waveform);

results_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_results.mat");
save(results_path, 'results');

%% PLOT
response_fig = figure('Visible', 'on');
tiledlayout(5, 1);

nexttile;
plot(waveform_time, vin_waveform, 'LineWidth', 1.2);
ylabel('Vin (V)');
title('Code-Only DT Second-Order CIFF DSM with Within-Phase Settling');
grid on;

nexttile;
plot(waveform_time, int1_waveform, 'LineWidth', 1.0);
ylabel('Int1 (V)');
grid on;

nexttile;
plot(waveform_time, int2_waveform, 'LineWidth', 1.0);
ylabel('Int2 (V)');
grid on;

nexttile;
plot(waveform_time, summer_waveform, 'LineWidth', 1.0);
hold on;
stairs(waveform_time, code_waveform, '--', 'LineWidth', 1.0);
ylabel('Sum / Code');
legend('Quantizer input', 'ADC code', 'Location', 'best');
grid on;
hold off;

nexttile;
stairs(waveform_time, phi1_waveform, '-.', 'LineWidth', 1.0);
hold on;
stairs(waveform_time, phi2_waveform, '-', 'LineWidth', 1.0);
ylabel('Phase');
xlabel('Time (s)');
ylim([-0.05 1.05]);
legend('phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

response_plot_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_response.png");
response_fig_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_response.fig");
saveas(response_fig, response_plot_path);
savefig(response_fig, response_fig_path);

zoom_cycles = 4;
zoom_mask = waveform_time <= zoom_cycles * Ts;
settling_fig = figure('Visible', 'on');
tiledlayout(4, 1);

nexttile;
plot(waveform_time(zoom_mask), int1_waveform(zoom_mask), 'LineWidth', 1.3);
ylabel('Int1 (V)');
title(sprintf('Code-Only DT DSM Within-Phase Settling (%d-cycle zoom)', zoom_cycles));
grid on;

nexttile;
plot(waveform_time(zoom_mask), int2_waveform(zoom_mask), 'LineWidth', 1.3);
ylabel('Int2 (V)');
grid on;

nexttile;
plot(waveform_time(zoom_mask), summer_waveform(zoom_mask), 'LineWidth', 1.3);
ylabel('Summer (V)');
grid on;

nexttile;
stairs(waveform_time(zoom_mask), phi1_waveform(zoom_mask), '-.', 'LineWidth', 1.0);
hold on;
stairs(waveform_time(zoom_mask), phi2_waveform(zoom_mask), '-', 'LineWidth', 1.0);
ylabel('Phase');
xlabel('Time (s)');
ylim([-0.05 1.05]);
legend('phi1', 'phi2', 'Location', 'best');
grid on;
hold off;

settling_plot_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_settling_zoom.png");
settling_fig_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_settling_zoom.fig");
saveas(settling_fig, settling_plot_path);
savefig(settling_fig, settling_fig_path);

int1_transition_span = zeros(N_cycles, 1);
int2_transition_span = zeros(N_cycles, 1);
for k = 1:N_cycles
    cycle_idx = (k - 1) * pts_per_cycle + (1:pts_per_cycle);
    int1_transition_span(k) = max(int1_waveform(cycle_idx(phi2_active))) - ...
        min(int1_waveform(cycle_idx(phi2_active)));
    int2_transition_span(k) = max(int2_waveform(cycle_idx(phi1_active))) - ...
        min(int2_waveform(cycle_idx(phi1_active)));
end
[~, int1_zoom_cycle] = max(int1_transition_span);
[~, int2_zoom_cycle] = max(int2_transition_span);
int1_zoom_idx = (int1_zoom_cycle - 1) * pts_per_cycle + find(phi2_active);
int2_zoom_idx = (int2_zoom_cycle - 1) * pts_per_cycle + find(phi1_active);

transition_fig = figure('Visible', 'on');
tiledlayout(2, 1);

nexttile;
plot((local_time(phi2_active) - phi2_start) * 1e9, ...
    int1_waveform(int1_zoom_idx), 'LineWidth', 1.5);
xlim([0 min(phi2.get_track_time() * 1e9, 5)]);
xlabel('Elapsed physical phi2 time (ns)');
ylabel('Int1 (V)');
title(sprintf('Largest Int1 Transfer Settling, Cycle %d', int1_zoom_cycle - 1));
grid on;

nexttile;
plot(local_time(phi1_active) * 1e9, int2_waveform(int2_zoom_idx), 'LineWidth', 1.5);
xlim([0 min(phi1.get_track_time() * 1e9, 5)]);
xlabel('Elapsed physical phi1 time (ns)');
ylabel('Int2 (V)');
title(sprintf('Largest Int2 Transfer Settling, Cycle %d', int2_zoom_cycle - 1));
grid on;

transition_plot_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_settling_transition_zoom.png");
transition_fig_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_settling_transition_zoom.fig");
saveas(transition_fig, transition_plot_path);
savefig(transition_fig, transition_fig_path);

sampled_fig = figure('Visible', 'on');
tiledlayout(2, 1);

nexttile;
stem(sample_number, quantizer_code, '.', 'MarkerSize', 8);
xlabel('Sample index');
ylabel('ADC code');
title(sprintf('Code-Only DT DSM Sampled Output (%d points)', N_cycles));
grid on;

nexttile;
plot(sample_number, summer_output, 'LineWidth', 1.0);
xlabel('Sample index');
ylabel('Summer output (V)');
grid on;

sampled_plot_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_sampled_output_1024.png");
sampled_fig_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_sampled_output_1024.fig");
saveas(sampled_fig, sampled_plot_path);
savefig(sampled_fig, sampled_fig_path);

fft_len = N_cycles;
window = hann(fft_len);
fft_mag = abs(fft(sampled_code_centered .* window));
half_bins = floor(fft_len / 2);
fft_freq_hz = (0:(half_bins - 1)).' * (Fs / fft_len);
fft_mag_db = 20 * log10(max(fft_mag(1:half_bins), 1e-12) / ...
    max(max(fft_mag(1:half_bins)), 1e-12));

fft_fig = figure('Visible', 'on');
semilogx(fft_freq_hz / 1e6, fft_mag_db, 'LineWidth', 1.2);
xlabel('Frequency (MHz)');
ylabel('Magnitude (dBFS-like)');
title(sprintf('Code-Only DT DSM Output FFT (%d-point, fin = Fs*11/1024)', fft_len));
grid on;

fft_plot_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_output_fft_1024.png");
fft_fig_path = fullfile(cfg.paths.dump_dir, "dtdsm_2nd_order_ciff_code_output_fft_1024.fig");
saveas(fft_fig, fft_plot_path);
savefig(fft_fig, fft_fig_path);

fprintf('Code-only simulation completed without creating a Simulink model.\n');
fprintf('Saved results to %s\n', results_path);
fprintf('Integrator 1 ideal gain = %0.4f V/V\n', int1.get_ideal_residue_gain());
fprintf('Integrator 2 ideal gain = %0.4f V/V\n', int2.get_closed_loop_gain());
fprintf('Feedforward gains = [%0.4f, %0.4f] V/V\n', sumff.get_closed_loop_gain());
fprintf('Quantizer levels = %d\n', adc1.get_nlevels());
fprintf('Integrator 1 downstream sampling load = %0.3e F\n', int1.get_downstream_sampling_load());
fprintf('Integrator 2 downstream sampling load = %0.3e F\n', int2.get_downstream_sampling_load());
fprintf('Sampled output points captured = %d\n', N_cycles);
fprintf('Within-phase waveform points captured = %d\n', numel(waveform_time));
fprintf('Saved settling zoom to %s\n', settling_plot_path);
fprintf('Saved transition settling zoom to %s\n', transition_plot_path);
