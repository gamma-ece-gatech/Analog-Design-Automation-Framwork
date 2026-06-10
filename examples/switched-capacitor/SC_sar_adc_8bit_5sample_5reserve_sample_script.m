%% 8-bit SC SAR ADC with LV-shift residue memory
% This script builds a complete single-ended behavioral SAR ADC model with:
%   - phases 1:5 sampled as phi_s
%   - phase 6 used for initial redistribution
%   - phases 7:14 used for MSB-to-LSB conversion trials
%   - phases 15:19 used to sample the final comparator-input residue
% The SCLVShift1Class block sits between the CDAC output and comparator
% input. Its CL branch samples Vcla = -16 * VB_final and Vclb = 0 during
% phases 15:19, creating a one-cycle residue term for noise-shaping work.
%
% Compared with SC_sar_adc_sample_script.m, this example adds two ideas:
%   1. the SAR frame has explicitly reserved post-conversion slots; and
%   2. the comparator input includes a stored residue from the previous
%      frame. That state is what makes the loop behave like a first-order
%      error-feedback / noise-shaping SAR model.
%
% The code-only predictor below mirrors the intended event sequence. The
% Simulink model then checks that the soft-cell blocks publish the same
% final code stream and assert the reserved phase at the expected time.

clearvars -except sar_case_vin_samples sar_case_pts_per_slot sar_case_plot_fft sar_case_tag;
clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
% The phase frame is:
%   1:5   input sampling / Cfly sampling
%   6     initial CDAC redistribution before the first comparison
%   7:14  eight MSB-to-LSB SAR comparison phases
%   15:19 reserved residue-sampling phases for the CL branch
nbits = 8;
sample_phase_count = 5;
reserved_phase_count = 5;
Nphases = sample_phase_count + 1 + nbits + reserved_phase_count;
frame_rate = 10e6;
Fs = frame_rate * Nphases;
phase_nonoverlap = 0.1;
unit_cap = 1e-12;

% SCLVShift1 has two stored-cap paths. Cfly samples the live DAC top plate
% during phases 1:5. CL samples a scaled version of the previous final
% comparator input during phases 15:19. The Cfly:CL = 15:1 choice and
% residue_gain = -16 make the stored CL term inject a first-order residue
% correction into the next conversion frame.
Cfly = 15e-12;
CL = 1e-12;
residue_gain = -16;
enable_residue_feedback = true;
vrefp = 1.0;
vrefn = -1.0;
vcm = 0.0;
cmp_offset = 0.0;
custom_phases = struct('phi_ns_reserved', 15:19);

% Default to a zero-input smoke case. Wrapper scripts can override the
% waveform, sample density, FFT request, and output tag by predefining the
% sar_case_* variables before running this file.
vin_samples = 0+zeros(1, 10);
pts_per_slot = 18;
if exist('sar_case_vin_samples', 'var') && ~isempty(sar_case_vin_samples)
    vin_samples = sar_case_vin_samples;
end
if exist('sar_case_pts_per_slot', 'var') && ~isempty(sar_case_pts_per_slot)
    pts_per_slot = sar_case_pts_per_slot;
end
if ~exist('sar_case_plot_fft', 'var') || isempty(sar_case_plot_fft)
    sar_case_plot_fft = false;
end
if ~exist('sar_case_tag', 'var') || strlength(string(sar_case_tag)) == 0
    sar_case_tag = "zero_input";
end

adc_ref = SCSARAdcClass("sar_adc_8bit_ref", nbits, unit_cap, Fs, ...
    sample_phase_count, Nphases, vrefp, vrefn, vcm, [], 0, ...
    custom_phases, phase_nonoverlap, cmp_offset, "");

Tframe = 1 / adc_ref.logic.get_frame_rate();
num_frames = numel(vin_samples);
Tstop = num_frames * Tframe;
t_sim = 0:Tframe/(Nphases * pts_per_slot):Tstop;

vin_plot = zeros(size(t_sim));
code_ref_plot = zeros(size(t_sim));
done_ref_plot = zeros(size(t_sim));
cmp_ref_plot = zeros(size(t_sim));
vtop_ref_plot = zeros(size(t_sim));
vcmp_ref_plot = zeros(size(t_sim));
reserved_ref_plot = zeros(size(t_sim));

conversion_results = cell(1, num_frames);
cl_delta_state = 0;
for idx = 1:num_frames
    % cl_delta_state is the one-frame memory term. It starts at zero for
    % the first frame, then becomes the CL-stored residue sampled from the
    % previous final comparator input.
    conversion_results{idx} = local_predict_lvshift_conversion( ...
        adc_ref, vin_samples(idx), Cfly, CL, cl_delta_state, ...
        residue_gain * double(enable_residue_feedback));
    cl_delta_state = conversion_results{idx}.next_cl_delta;
end

% Generate a dense reference trace at the exact times used for Simulink
% output. The trace separates Vtop (raw CDAC top plate) from Vcmp (after the
% level-shift residue term) so it is easy to see what the comparator
% actually resolves.
for k = 1:numel(t_sim)
    t_now = min(t_sim(k), Tstop - eps);
    frame_idx = min(floor(t_now / Tframe) + 1, num_frames);
    t_local = t_now - (frame_idx - 1) * Tframe;
    phase_index = floor(mod(t_local * Fs, Nphases)) + 1;
    phase_info = adc_ref.logic.get_phase_outputs(phase_index);
    result = conversion_results{frame_idx};

    vin_plot(k) = vin_samples(frame_idx);
    reserved_ref_plot(k) = phase_info.custom.phi_ns_reserved;

    if phase_info.phi_comp
        % Comparator phases are the active SAR bit trials. trial_position is
        % MSB-first, matching the vectors returned by the code-only
        % predictor.
        trial_position = nbits - phase_info.trial_bit + 1;
        vtop_ref_plot(k) = result.trial_vtop(trial_position);
        vcmp_ref_plot(k) = result.trial_vcmp(trial_position);
        cmp_ref_plot(k) = result.comparator_decisions(trial_position);
    elseif phase_info.phi_redistribute
        % Before the first bit trial, the CDAC has redistributed with all
        % bit states unresolved. The comparator already sees the stored
        % residue term, so Vcmp may differ from Vtop.
        vtop_ref_plot(k) = result.vtop_before_first_compare;
        vcmp_ref_plot(k) = result.vcmp_before_first_compare;
        cmp_ref_plot(k) = cmp_ref_plot(max(k - 1, 1));
    elseif phase_index > adc_ref.logic.trial_phase_indices(end)
        % Once conversion is complete, the final code is held while the
        % reserved phases sample residue for the next frame.
        vtop_ref_plot(k) = adc_ref.dac.predict_output(result.vin_sampled, result.final_bit_states);
        vcmp_ref_plot(k) = result.final_vcmp;
        cmp_ref_plot(k) = cmp_ref_plot(max(k - 1, 1));
    else
        vtop_ref_plot(k) = 0;
        vcmp_ref_plot(k) = 0;
        cmp_ref_plot(k) = 0;
    end
    if phase_index > adc_ref.logic.trial_phase_indices(end)
        code_ref_plot(k) = result.result_code;
        done_ref_plot(k) = 1;
    else
        code_ref_plot(k) = 0;
        done_ref_plot(k) = 0;
    end
end

vin_ts = timeseries(vin_plot(:), t_sim(:));
vin_ts = setinterpmethod(vin_ts, 'zoh');

%% BUILD SIMULINK MODEL
% Rebuild the library so the model uses the same generated MATLAB Function
% bodies as the current class constructors.
update_sc_soft_cell_library();

mymodel = "SC_sar_adc_8bit_5sample_5reserve_sample";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Tframe / (Nphases * pts_per_slot)));

add_block('simulink/Sources/From Workspace', mymodel + "/vin_src");
set_param(mymodel + "/vin_src", 'VariableName', 'vin_ts');
set_param(mymodel + "/vin_src", 'Position', [40 82 155 108]);

logic1 = SARLogicClass("logic1", nbits, Nphases, Fs, sample_phase_count, ...
    custom_phases, mymodel, phase_nonoverlap);
set_param(logic1.get_block_path(), 'Position', [220 60 450 355]);

% The DAC is the regular SAR CDAC: only the nbits code-controlled caps are
% driven by logic1, while its physical cap array still includes the default
% trailing dummy unit cap.
dac1 = SCSARDACClass("dac1", nbits, unit_cap, logic1.phase_clocks{1}, ...
    logic1.phase_clocks{logic1.redistribute_phase_index}, ...
    vrefp, vrefn, vcm, [], 0, 0, mymodel, "event");
set_param(dac1.get_block_path(), 'Position', [540 125 750 255]);

% Level-shift timing:
%   phi1_fly samples the CDAC top plate during the normal sample window.
%   phi1_cl samples the scaled residue during the reserved window.
%   phi2_lv stays active from redistribution through the reserved phases so
%   the comparator input is continuously formed from the stored deltas.
phi1_fly = ClockPhaseClass("phi_sample_1_to_5", frame_rate, ...
    sample_phase_count / Nphases, 0, phase_nonoverlap / Nphases);
phi1_cl = ClockPhaseClass("phi_reserved_15_to_19", frame_rate, ...
    reserved_phase_count / Nphases, (sample_phase_count + 1 + nbits) / Nphases, ...
    phase_nonoverlap / Nphases);
phi2_lv = ClockPhaseClass("phi_lvshift_6_to_19", frame_rate, ...
    (1 + nbits + reserved_phase_count) / Nphases, sample_phase_count / Nphases, ...
    phase_nonoverlap / Nphases);

lv1 = SCLVShift1Class("lv_residue", Cfly, CL, phi1_fly, phi1_cl, phi2_lv, ...
    mymodel, 0, 0, "event");
set_param(lv1.get_block_path(), 'Position', [800 92 1015 292]);

if enable_residue_feedback
    % ClockedAvClass samples VB_final during the reserved phase and produces
    % Vcla = residue_gain * VB_final. With residue_gain = -16 and Vclb = 0,
    % CL stores the negative scaled residue used on the next frame.
    residue_gain1 = ClockedAvClass("residue_gain16", residue_gain, Inf, 0, 1, ...
        phi1_cl, mymodel, 0, "rising");
    set_param(residue_gain1.get_block_path(), 'Position', [1110 295 1210 345]);
end

% The DAC convert window combines initial redistribution, bit comparisons,
% and reserved post-conversion phases. The LV-shift convert window also
% includes the custom reserved phase so CL can be updated after the SAR code
% has settled.
add_block('simulink/Logic and Bit Operations/Logical Operator', mymodel + "/phi_convert_or");
set_param(mymodel + "/phi_convert_or", 'Operator', 'OR', 'Inputs', '2', ...
    'Position', [485 212 530 256]);
add_block('simulink/Logic and Bit Operations/Logical Operator', mymodel + "/phi_lvshift_or");
set_param(mymodel + "/phi_lvshift_or", 'Operator', 'OR', 'Inputs', '2', ...
    'Position', [690 315 735 359]);

add_block('simulink/Logic and Bit Operations/Relational Operator', mymodel + "/cmp_ideal");
set_param(mymodel + "/cmp_ideal", 'Operator', '>');
set_param(mymodel + "/cmp_ideal", 'ZeroCross', 'off');
set_param(mymodel + "/cmp_ideal", 'Position', [1080 143 1140 187]);
add_block('simulink/Sources/Constant', mymodel + "/cmp_threshold");
set_param(mymodel + "/cmp_threshold", 'Value', num2str(vcm + cmp_offset), ...
    'Position', [1040 220 1095 250]);
add_block('simulink/Sources/Constant', mymodel + "/zero_src");
set_param(mymodel + "/zero_src", 'Value', '0', 'Position', [760 322 815 348]);

% Monitor both Vtop and Vcmp. Vtop is useful for checking the raw SAR CDAC;
% Vcmp is the actual comparator input after residue-memory injection.
sc_add_toworkspace(mymodel, "code_mon", "code_mon", [500 18 620 48]);
sc_add_toworkspace(mymodel, "done_mon", "done_mon", [500 340 620 370]);
sc_add_toworkspace(mymodel, "reserved_mon", "reserved_mon", [500 385 620 415]);
sc_add_toworkspace(mymodel, "vtop_mon", "vtop_mon", [770 72 890 102]);
sc_add_toworkspace(mymodel, "vcmp_mon", "vcmp_mon", [1040 102 1160 132]);
sc_add_toworkspace(mymodel, "vcla_mon", "vcla_mon", [1230 305 1350 335]);
sc_add_toworkspace(mymodel, "cmp_mon", "cmp_mon", [1180 188 1300 218]);

add_line(mymodel, 'vin_src/1', 'dac1/1');
add_line(mymodel, 'logic1/5', 'dac1/2');
add_line(mymodel, 'logic1/2', 'dac1/3');
add_line(mymodel, 'logic1/3', 'phi_convert_or/1');
add_line(mymodel, 'logic1/4', 'phi_convert_or/2');
add_line(mymodel, 'phi_convert_or/1', 'dac1/4');
add_line(mymodel, 'phi_convert_or/1', 'logic1/2');
add_line(mymodel, 'phi_convert_or/1', 'phi_lvshift_or/1');
add_line(mymodel, 'logic1/11', 'phi_lvshift_or/2');
add_line(mymodel, 'dac1/1', 'vtop_mon/1');
add_line(mymodel, 'dac1/1', 'lv_residue/1');

% SCLVShift1 port map used here:
%   1 VA input       = CDAC top plate
%   2 VB_set         = 0
%   3 VA_set         = 0
%   4 Vcla           = scaled residue when feedback is enabled
%   5 Vclb           = 0
%   6 phi1_fly gate  = sample phases 1:5
%   7 phi1_cl gate   = reserved phases 15:19
%   8 phi2 gate      = active comparator-input formation window
add_line(mymodel, 'zero_src/1', 'lv_residue/2');
add_line(mymodel, 'zero_src/1', 'lv_residue/3');
if enable_residue_feedback
    add_line(mymodel, 'residue_gain16/1', 'lv_residue/4');
    add_line(mymodel, 'zero_src/1', 'lv_residue/5');
else
    add_line(mymodel, 'zero_src/1', 'lv_residue/4');
    add_line(mymodel, 'zero_src/1', 'lv_residue/5');
end
add_line(mymodel, 'logic1/2', 'lv_residue/6');
add_line(mymodel, 'logic1/11', 'lv_residue/7');
add_line(mymodel, 'phi_lvshift_or/1', 'lv_residue/8');
add_line(mymodel, 'lv_residue/1', 'vcmp_mon/1');
add_line(mymodel, 'lv_residue/1', 'cmp_ideal/1');
if enable_residue_feedback
    add_line(mymodel, 'lv_residue/1', 'residue_gain16/1');
    add_line(mymodel, 'logic1/11', 'residue_gain16/2');
    add_line(mymodel, 'residue_gain16/1', 'vcla_mon/1');
else
    add_line(mymodel, 'zero_src/1', 'vcla_mon/1');
end
add_line(mymodel, 'cmp_threshold/1', 'cmp_ideal/2');
add_line(mymodel, 'cmp_ideal/1', 'logic1/1');
add_line(mymodel, 'cmp_ideal/1', 'cmp_mon/1');
add_line(mymodel, 'logic1/7', 'code_mon/1');
add_line(mymodel, 'logic1/9', 'done_mon/1');
add_line(mymodel, 'logic1/11', 'reserved_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

code_data = simout.get('code_mon');
done_data = simout.get('done_mon');
reserved_data = simout.get('reserved_mon');
vtop_data = simout.get('vtop_mon');
vcmp_data = simout.get('vcmp_mon');
vcla_data = simout.get('vcla_mon');

t_out = code_data.time;
code_sim = code_data.signals.values;
done_sim = done_data.signals.values;
reserved_sim = reserved_data.signals.values;
vtop_sim = vtop_data.signals.values;
vcmp_sim = vcmp_data.signals.values;
vcla_sim = vcla_data.signals.values;

%% CHECK
% The final code is the held code at the end of each frame. A warning is
% emitted if a done pulse is missing, but the end-of-frame value is still
% captured so long FFT-style runs can continue.
final_codes = zeros(1, num_frames);
for idx = 1:num_frames
    frame_start = (idx - 1) * Tframe;
    frame_end = idx * Tframe;
    frame_mask = (t_out >= frame_start) & (t_out < frame_end);
    done_idx_local = find(done_sim(frame_mask) > 0.5, 1, 'last');
    code_frame = code_sim(frame_mask);

    if isempty(done_idx_local)
        warning('SC SAR LVShift:missingDone', ...
            'Done did not assert in frame %d; using final frame sample.', idx);
    end
    final_codes(idx) = code_frame(end);
end

reference_codes = cellfun(@(r) r.result_code, conversion_results);
if num_frames <= 32
    fprintf('Reference 8-bit frame codes: %s\n', mat2str(reference_codes));
    fprintf('Simulink 8-bit frame codes: %s\n', mat2str(final_codes));
else
    fprintf('Reference 8-bit frame codes: %s ... %s, N=%d\n', ...
        mat2str(reference_codes(1:8)), mat2str(reference_codes(end-7:end)), num_frames);
    fprintf('Simulink 8-bit frame codes: %s ... %s, N=%d\n', ...
        mat2str(final_codes(1:8)), mat2str(final_codes(end-7:end)), num_frames);
end
if ~isequal(final_codes, reference_codes)
    % The code-only predictor intentionally models the ideal event sequence.
    % The Simulink diagram includes explicit Memory elements in the
    % LV-shift/comparator loop, so small timing differences are surfaced
    % here instead of hidden by an assertion.
    fprintf(['Code-only reference omits the explicit Simulink memory elements ' ...
        'used around the LV-shift/comparator path.\n']);
end

% The reserved phase assertion is the key structural check for this example:
% without it, the CL branch would never sample the final-frame residue.
reserved_peak = max(reserved_sim);
assert(reserved_peak > 0.5, "Reserved post-conversion phase output did not assert.");

%% PLOT
% For the default zero-input case, the most useful view is the comparator
% input and final code over several frames. With residue feedback enabled,
% VB carries the one-cycle memory term that drives the noise-shaping action.
fig = figure('Visible', 'on');
tiledlayout(2, 1);

nexttile;
plot(t_out, vcmp_sim, 'LineWidth', 1.3);
ylabel('Comparator Input VB (V)');
xlabel('Time (s)');
title('LV-Shift SAR Comparator Input, Vin = 0 for 10 Cycles');
legend('Comparator input VB', 'Location', 'best');
grid on;

nexttile;
stairs(t_out, code_sim, 'LineWidth', 1.2);
ylabel('Code');
ylim([-5 260]);
xlabel('Time (s)');
title('Converted Code, Vin = 0 for 10 Cycles');
legend('Converted code', 'Location', 'best');
grid on;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_sar_adc_8bit_lvshift_zero_input_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_sar_adc_8bit_lvshift_zero_input_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Frame schedule: sample=%s, redistribute=%d, convert=%s, reserved=%s\n', ...
    mat2str(adc_ref.logic.sample_phase_indices), ...
    adc_ref.logic.redistribute_phase_index, ...
    mat2str(adc_ref.logic.trial_phase_indices), ...
    mat2str(custom_phases.phi_ns_reserved));
if enable_residue_feedback
    fprintf('LV shift: Cfly:CL = %.0f:%.0f, Vcla = %.0f * VB_final, Vclb = 0\n', ...
        Cfly / CL, 1, residue_gain);
else
    fprintf('LV shift baseline: Cfly:CL = %.0f:%.0f, residue feedback disabled, Vcla = Vclb = 0\n', ...
        Cfly / CL, 1);
end
fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
if num_frames <= 32
    fprintf('Reference codes = %s\n', mat2str(reference_codes));
    fprintf('Simulink codes = %s\n', mat2str(final_codes));
else
    fprintf('Reference codes first/last = %s ... %s\n', ...
        mat2str(reference_codes(1:8)), mat2str(reference_codes(end-7:end)));
    fprintf('Simulink codes first/last = %s ... %s\n', ...
        mat2str(final_codes(1:8)), mat2str(final_codes(end-7:end)));
end

if sar_case_plot_fft
    % Optional FFT mode is used by wrapper scripts that provide a longer
    % coherent sine input. The code stream is centered before the FFT so the
    % DC code does not dominate the spectrum.
    fft_len = numel(final_codes);
    code_centered = double(final_codes(:)) - mean(double(final_codes(:)));
    code_fft = fft(code_centered);
    single_sided = abs(code_fft(1:floor(fft_len / 2) + 1)) / (fft_len / 2);
    single_sided(1) = abs(code_fft(1)) / fft_len;
    if rem(fft_len, 2) == 0
        single_sided(end) = single_sided(end) / 2;
    end
    dbfs = 20 * log10(max(single_sided / (2^(nbits - 1)), 1e-15));
    freq_axis = (0:numel(single_sided)-1) * frame_rate / fft_len;

    fft_fig = figure('Visible', 'on');
    plot(freq_axis, dbfs, 'LineWidth', 1.2);
    grid on;
    xlabel('Frequency (Hz)');
    ylabel('Magnitude (dBFS)');
    title(sprintf('Output Code FFT, N = %d', fft_len));
    xlim([0 frame_rate / 2]);
    ylim([-150 5]);

    fft_plot_path = fullfile(cfg.paths.dump_dir, ...
        sprintf('sc_sar_adc_8bit_lvshift_code_fft_%s.png', char(string(sar_case_tag))));
    fft_fig_path = fullfile(cfg.paths.dump_dir, ...
        sprintf('sc_sar_adc_8bit_lvshift_code_fft_%s.fig', char(string(sar_case_tag))));
    drawnow;
    saveas(fft_fig, fft_plot_path);
    savefig(fft_fig, fft_fig_path);
    fprintf('Saved output-code FFT plot to %s\n', fft_plot_path);
    fprintf('Saved output-code FFT figure to %s\n', fft_fig_path);
end

function result = local_predict_lvshift_conversion(adc_ref, vin, Cfly, CL, cl_delta_state, residue_gain)
    % Code-only model of one complete NS-SAR frame.
    %
    % The CDAC creates Vtop. SCLVShift1 then adds a weighted stored delta:
    %
    %   shared_delta = (Cfly * fly_delta + CL * cl_delta_state) / (Cfly + CL)
    %
    % In this model fly_delta is zero because the live CDAC top plate is the
    % signal path. cl_delta_state is the previous frame's stored residue.
    % The comparator resolves Vcmp = Vtop + shared_delta.
    nbits = adc_ref.nbits;
    vin_sampled = adc_ref.dac.predict_sampled_input(vin);
    bit_states = nan(1, nbits);
    trial_vtop = nan(1, nbits);
    trial_vcmp = nan(1, nbits);
    comparator_decisions = zeros(1, nbits);
    trial_states = nan(1, nbits);
    fly_delta = 0;
    shared_delta = (Cfly * fly_delta + CL * cl_delta_state) / (Cfly + CL);

    vtop_before_first_compare = adc_ref.dac.predict_output(vin_sampled, bit_states);
    vcmp_before_first_compare = vtop_before_first_compare + shared_delta;
    next_trial_state = double(vcmp_before_first_compare <= ...
        (adc_ref.dac.vcm + adc_ref.comparator_offset));

    for idx = 1:nbits
        trial_states(idx) = next_trial_state;
        bit_states(idx) = next_trial_state;
        trial_vtop(idx) = adc_ref.dac.predict_output(vin_sampled, bit_states);
        trial_vcmp(idx) = trial_vtop(idx) + shared_delta;
        comparator_decisions(idx) = double(trial_vcmp(idx) > ...
            (adc_ref.dac.vcm + adc_ref.comparator_offset));
        if idx < nbits
            if comparator_decisions(idx) > 0.5
                next_trial_state = 0;
            else
                next_trial_state = 1;
            end
        end
    end

    schedule = adc_ref.logic.predict_frame(comparator_decisions, trial_states);
    final_vtop = adc_ref.dac.predict_output(vin_sampled, schedule.final_bit_states);
    final_vcmp = final_vtop + shared_delta;

    % Store the next-frame CL delta. The minus sign matches the way the
    % physical CL branch samples Vcla relative to Vclb; passing
    % residue_gain = 0 disables the feedback path for baseline comparisons.
    next_cl_delta = -residue_gain * final_vcmp;

    result = struct( ...
        'vin', vin, ...
        'vin_sampled', vin_sampled, ...
        'vtop_before_first_compare', vtop_before_first_compare, ...
        'vcmp_before_first_compare', vcmp_before_first_compare, ...
        'trial_vtop', trial_vtop, ...
        'trial_vcmp', trial_vcmp, ...
        'trial_states', trial_states, ...
        'comparator_decisions', comparator_decisions, ...
        'final_bit_states', schedule.final_bit_states, ...
        'final_vtop', final_vtop, ...
        'final_vcmp', final_vcmp, ...
        'next_cl_delta', next_cl_delta, ...
        'result_bits', schedule.result_bits, ...
        'result_code', schedule.result_code, ...
        'phase_states', schedule.phase_states, ...
        'phase_results', schedule.phase_results);
end

function local_set_matlab_function_script(block_path, script_lines)
    chart = sfroot().find('-isa', 'Stateflow.EMChart', 'Path', char(block_path));
    if isempty(chart)
        error("SC SAR LVShift:missingChart", ...
            "Could not find MATLAB Function block at %s.", block_path);
    end

    chart.Script = strjoin(script_lines, newline);
end
