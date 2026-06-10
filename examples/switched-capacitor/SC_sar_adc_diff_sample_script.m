%% Complete fully differential SC SAR ADC behavioral sample
% This script closes one SARLogicClass with complementary plus/minus
% SCSARDACClass halves and an ideal differential comparator, then checks the
% full conversion loop in MATLAB and Simulink.

clear; clc; fclose('all');

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
addpath(genpath(fullfile(repo_root, 'analog_soft_cell_library')));
cfg = setup_project_environment(repo_root);

warning('off', 'all');
warning('on', 'SoftCells:general');

%% PARAMETERS
nbits = 4;
Fs = 120e6;
Nphases = 12;
sample_phase_count = 2;
phase_nonoverlap = 0.1;
unit_cap = 1e-12;
vrefp = 1.0;
vrefn = -1.0;
vcm = 0.0;
cmp_offset = 0.0;
custom_phases = struct('phi_a', [9 10], 'phi_b', 11);
vid_samples = [-1.5 -0.7 -0.1 0.2 0.6 1.1];
vin_p_samples = vcm + 0.5 * vid_samples;
vin_n_samples = vcm - 0.5 * vid_samples;
pts_per_slot = 18;

logic_ref = SARLogicClass("sar_logic_ref", nbits, Nphases, Fs, sample_phase_count, ...
    custom_phases, "", phase_nonoverlap);
dac_n_ref = SCSARDACClass("sar_dac_n_ref", nbits, unit_cap, logic_ref.phase_clocks{1}, ...
    logic_ref.phase_clocks{logic_ref.redistribute_phase_index}, ...
    vrefp, vrefn, vcm, [], 0, 0, "", "event");
dac_p_ref = SCSARDACClass("sar_dac_p_ref", nbits, unit_cap, logic_ref.phase_clocks{1}, ...
    logic_ref.phase_clocks{logic_ref.redistribute_phase_index}, ...
    vrefp, vrefn, vcm, [], 0, 0, "", "event");

frame_rate = logic_ref.get_frame_rate();
Tframe = 1 / frame_rate;
num_frames = numel(vid_samples);
Tstop = num_frames * Tframe;
t_sim = 0:Tframe/(Nphases * pts_per_slot):Tstop;

vid_plot = zeros(size(t_sim));
code_ref_plot = zeros(size(t_sim));
done_ref_plot = zeros(size(t_sim));
cmp_ref_plot = zeros(size(t_sim));
vdiff_ref_plot = zeros(size(t_sim));
vxp_ref_plot = zeros(size(t_sim));
vxn_ref_plot = zeros(size(t_sim));

conversion_results = cell(1, num_frames);
for idx = 1:num_frames
    conversion_results{idx} = local_predict_diff_conversion( ...
        logic_ref, dac_p_ref, dac_n_ref, vin_p_samples(idx), vin_n_samples(idx), cmp_offset);
end

for k = 1:numel(t_sim)
    t_now = min(t_sim(k), Tstop - eps);
    frame_idx = min(floor(t_now / Tframe) + 1, num_frames);
    t_local = t_now - (frame_idx - 1) * Tframe;
    phase_index = floor(mod(t_local * Fs, Nphases)) + 1;
    phase_info = logic_ref.get_phase_outputs(phase_index);
    result = conversion_results{frame_idx};

    vid_plot(k) = vid_samples(frame_idx);

    if phase_info.phi_comp
        trial_position = nbits - phase_info.trial_bit + 1;
        vxp_ref_plot(k) = result.trial_vxp(trial_position);
        vxn_ref_plot(k) = result.trial_vxn(trial_position);
        vdiff_ref_plot(k) = result.trial_vdiff(trial_position);
        cmp_ref_plot(k) = result.comparator_decisions(trial_position);
    elseif phase_info.phi_redistribute
        vxp_ref_plot(k) = result.vxp_before_first_compare;
        vxn_ref_plot(k) = result.vxn_before_first_compare;
        vdiff_ref_plot(k) = result.vdiff_before_first_compare;
        cmp_ref_plot(k) = cmp_ref_plot(max(k - 1, 1));
    elseif phase_index > logic_ref.trial_phase_indices(end)
        vxp_ref_plot(k) = dac_p_ref.predict_output(result.vin_p_sampled, result.final_bit_states_p);
        vxn_ref_plot(k) = dac_n_ref.predict_output(result.vin_n_sampled, result.final_bit_states_n);
        vdiff_ref_plot(k) = vxp_ref_plot(k) - vxn_ref_plot(k);
        cmp_ref_plot(k) = cmp_ref_plot(max(k - 1, 1));
    else
        vxp_ref_plot(k) = result.vxp_before_first_compare;
        vxn_ref_plot(k) = result.vxn_before_first_compare;
        vdiff_ref_plot(k) = result.vdiff_before_first_compare;
        cmp_ref_plot(k) = 0;
    end

    if phase_index > logic_ref.trial_phase_indices(end)
        code_ref_plot(k) = result.result_code;
        done_ref_plot(k) = 1;
    else
        code_ref_plot(k) = 0;
        done_ref_plot(k) = 0;
    end
end

vin_p_ts = timeseries(vin_p_samples(floor(min(t_sim, Tstop - eps) / Tframe) + 1).', t_sim(:));
vin_n_ts = timeseries(vin_n_samples(floor(min(t_sim, Tstop - eps) / Tframe) + 1).', t_sim(:));
vin_p_ts = setinterpmethod(vin_p_ts, 'zoh');
vin_n_ts = setinterpmethod(vin_n_ts, 'zoh');

%% BUILD SIMULINK MODEL
update_sc_soft_cell_library();

mymodel = "SC_sar_adc_diff_sample";
try
    open_system(new_system(mymodel));
catch
    close_system(mymodel, 0);
    open_system(new_system(mymodel));
end

set_param(mymodel, 'Solver', 'ode45');
set_param(mymodel, 'StopTime', num2str(Tstop));
set_param(mymodel, 'MaxStep', num2str(Tframe / (Nphases * pts_per_slot)));

add_block('simulink/Sources/From Workspace', mymodel + "/vin_p_src");
set_param(mymodel + "/vin_p_src", 'VariableName', 'vin_p_ts');
set_param(mymodel + "/vin_p_src", 'Position', [40 72 155 98]);
add_block('simulink/Sources/From Workspace', mymodel + "/vin_n_src");
set_param(mymodel + "/vin_n_src", 'VariableName', 'vin_n_ts');
set_param(mymodel + "/vin_n_src", 'Position', [40 132 155 158]);

logic1 = SARLogicClass("logic1", nbits, Nphases, Fs, sample_phase_count, custom_phases, mymodel, phase_nonoverlap);
set_param(logic1.get_block_path(), 'Position', [220 60 450 330]);

dac_n = SCSARDACClass("dac_n", nbits, unit_cap, logic1.phase_clocks{1}, ...
    logic1.phase_clocks{logic1.redistribute_phase_index}, ...
    vrefp, vrefn, vcm, [], 0, 0, mymodel, "event");
set_param(dac_n.get_block_path(), 'Position', [560 215 770 345]);

dac_p = SCSARDACClass("dac_p", nbits, unit_cap, logic1.phase_clocks{1}, ...
    logic1.phase_clocks{logic1.redistribute_phase_index}, ...
    vrefp, vrefn, vcm, [], 0, 0, mymodel, "event");
set_param(dac_p.get_block_path(), 'Position', [560 30 770 160]);

add_block('simulink/Math Operations/Gain', mymodel + "/negate_states");
set_param(mymodel + "/negate_states", 'Gain', '-1', 'Position', [485 60 530 90]);
add_block('simulink/Math Operations/Bias', mymodel + "/complement_states");
set_param(mymodel + "/complement_states", 'Bias', '1', 'Position', [550 60 600 90]);

add_block('simulink/Logic and Bit Operations/Logical Operator', mymodel + "/phi_convert_or");
set_param(mymodel + "/phi_convert_or", 'Operator', 'OR', 'Inputs', '2', ...
    'Position', [490 210 535 254]);
add_block('simulink/Math Operations/Sum', mymodel + "/vdiff_sum");
set_param(mymodel + "/vdiff_sum", 'Inputs', '+-', 'Position', [860 93 880 127]);
add_block('simulink/Math Operations/Bias', mymodel + "/cmp_offset");
set_param(mymodel + "/cmp_offset", 'Bias', num2str(cmp_offset), 'Position', [910 93 960 127]);
add_block('simulink/Logic and Bit Operations/Relational Operator', mymodel + "/cmp_ideal");
set_param(mymodel + "/cmp_ideal", 'Operator', '>');
set_param(mymodel + "/cmp_ideal", 'Position', [995 93 1055 127]);
add_block('simulink/Logic and Bit Operations/Logical Operator', mymodel + "/cmp_logic_map");
set_param(mymodel + "/cmp_logic_map", 'Operator', 'NOT', 'Position', [1085 93 1135 127]);
add_block('simulink/Sources/Constant', mymodel + "/cmp_zero");
set_param(mymodel + "/cmp_zero", 'Value', '0', 'Position', [995 155 1055 185]);
add_block('simulink/Discrete/Memory', mymodel + "/cmp_memory");
set_param(mymodel + "/cmp_memory", 'Position', [1170 93 1225 127]);

sc_add_toworkspace(mymodel, "code_mon", "code_mon", [500 18 620 48]);
sc_add_toworkspace(mymodel, "done_mon", "done_mon", [500 318 620 348]);
sc_add_toworkspace(mymodel, "vxp_mon", "vxp_mon", [800 18 920 48]);
sc_add_toworkspace(mymodel, "vxn_mon", "vxn_mon", [800 168 920 198]);
sc_add_toworkspace(mymodel, "vdiff_mon", "vdiff_mon", [910 48 1030 78]);
sc_add_toworkspace(mymodel, "cmp_mon", "cmp_mon", [1090 133 1210 163]);

add_line(mymodel, 'vin_p_src/1', 'dac_p/1');
add_line(mymodel, 'vin_n_src/1', 'dac_n/1');
add_line(mymodel, 'logic1/5', 'negate_states/1');
add_line(mymodel, 'negate_states/1', 'complement_states/1');
add_line(mymodel, 'complement_states/1', 'dac_p/2');
add_line(mymodel, 'logic1/5', 'dac_n/2');
add_line(mymodel, 'logic1/2', 'dac_p/3');
add_line(mymodel, 'logic1/2', 'dac_n/3');
add_line(mymodel, 'logic1/3', 'phi_convert_or/1');
add_line(mymodel, 'logic1/4', 'phi_convert_or/2');
add_line(mymodel, 'phi_convert_or/1', 'dac_p/4');
add_line(mymodel, 'phi_convert_or/1', 'dac_n/4');
add_line(mymodel, 'dac_p/1', 'vxp_mon/1');
add_line(mymodel, 'dac_n/1', 'vxn_mon/1');
add_line(mymodel, 'dac_p/1', 'vdiff_sum/1');
add_line(mymodel, 'dac_n/1', 'vdiff_sum/2');
add_line(mymodel, 'vdiff_sum/1', 'vdiff_mon/1');
add_line(mymodel, 'vdiff_sum/1', 'cmp_offset/1');
add_line(mymodel, 'cmp_offset/1', 'cmp_ideal/1');
add_line(mymodel, 'cmp_zero/1', 'cmp_ideal/2');
add_line(mymodel, 'cmp_ideal/1', 'cmp_logic_map/1');
add_line(mymodel, 'cmp_logic_map/1', 'cmp_memory/1');
add_line(mymodel, 'cmp_memory/1', 'logic1/1');
add_line(mymodel, 'cmp_ideal/1', 'cmp_mon/1');
add_line(mymodel, 'logic1/7', 'code_mon/1');
add_line(mymodel, 'logic1/9', 'done_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, "models", mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

code_data = simout.get('code_mon');
done_data = simout.get('done_mon');
vxp_data = simout.get('vxp_mon');
vxn_data = simout.get('vxn_mon');
vdiff_data = simout.get('vdiff_mon');

t_out = code_data.time;
code_sim = code_data.signals.values;
done_sim = done_data.signals.values;
vxp_sim = vxp_data.signals.values;
vxn_sim = vxn_data.signals.values;
vdiff_sim = vdiff_data.signals.values;

%% CHECK
final_codes = zeros(1, num_frames);
for idx = 1:num_frames
    frame_start = (idx - 1) * Tframe;
    frame_end = idx * Tframe;
    frame_mask = (t_out >= frame_start) & (t_out < frame_end);
    done_idx_local = find(done_sim(frame_mask) > 0.5, 1, 'first');
    code_frame = code_sim(frame_mask);

    if isempty(done_idx_local)
        final_codes(idx) = code_frame(end);
    else
        final_codes(idx) = code_frame(done_idx_local);
    end
end

reference_codes = cellfun(@(r) r.result_code, conversion_results);
fprintf('Reference differential frame codes: %s\n', mat2str(reference_codes));
fprintf('Simulink differential frame codes: %s\n', mat2str(final_codes));
assert(isequal(final_codes, reference_codes), ...
    "Simulink differential SAR ADC final frame codes did not match code-only reference.");

%% PLOT
fig = figure('Visible', 'on');
tiledlayout(2, 1);

nexttile;
yyaxis left;
hold on;
stairs(t_sim, vid_plot, 'LineWidth', 1.1);
plot(t_sim, vdiff_ref_plot, '--', 'LineWidth', 1.2);
plot(t_out, vdiff_sim, 'LineWidth', 1.3);
ylabel('Differential Voltage (V)');
yyaxis right;
stairs(t_out, done_sim, '-.', 'LineWidth', 1.0);
ylabel('done');
ylim([-0.05 1.05]);
xlabel('Time (s)');
title('Fully Differential Behavioral SC SAR ADC');
legend('Input V_{id}', 'Reference V_{xp}-V_{xn}', 'Simulink V_{xp}-V_{xn}', 'done', ...
    'Location', 'best');
grid on;
hold off;

nexttile;
yyaxis left;
hold on;
plot(t_sim, vxp_ref_plot, '--', 'LineWidth', 1.1);
plot(t_sim, vxn_ref_plot, '--', 'LineWidth', 1.1);
plot(t_out, vxp_sim, 'LineWidth', 1.2);
plot(t_out, vxn_sim, 'LineWidth', 1.2);
ylabel('Top-Plate Voltage (V)');
yyaxis right;
stairs(t_sim, code_ref_plot / max(reference_codes), ':', 'LineWidth', 1.0);
stairs(t_out, code_sim / max(reference_codes), 'LineWidth', 1.1);
ylabel('Normalized code');
ylim([-0.05 1.05]);
xlabel('Time (s)');
legend('Reference Vxp', 'Reference Vxn', 'Simulink Vxp', 'Simulink Vxn', ...
    'Reference code', 'Simulink code', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_sar_adc_diff_sample_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_sar_adc_diff_sample_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, "models", mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Reference differential codes = %s\n', mat2str(reference_codes));
fprintf('Simulink differential codes = %s\n', mat2str(final_codes));

function result = local_predict_diff_conversion(logic_ref, dac_p_ref, dac_n_ref, vin_p, vin_n, cmp_offset)
    nbits = logic_ref.B;
    vin_p_sampled = dac_p_ref.predict_sampled_input(vin_p);
    vin_n_sampled = dac_n_ref.predict_sampled_input(vin_n);
    bit_states_n = nan(1, nbits);
    trial_states_n = nan(1, nbits);
    trial_vxp = nan(1, nbits);
    trial_vxn = nan(1, nbits);
    trial_vdiff = nan(1, nbits);
    comparator_decisions = zeros(1, nbits);

    bit_states_p = local_complement_states(bit_states_n);
    vxp_before = dac_p_ref.predict_output(vin_p_sampled, bit_states_p);
    vxn_before = dac_n_ref.predict_output(vin_n_sampled, bit_states_n);
    vdiff_before = vxp_before - vxn_before;
    next_trial_state_n = double(vdiff_before > -cmp_offset);

    for idx = 1:nbits
        trial_states_n(idx) = next_trial_state_n;
        bit_states_n(idx) = next_trial_state_n;
        bit_states_p = local_complement_states(bit_states_n);
        trial_vxp(idx) = dac_p_ref.predict_output(vin_p_sampled, bit_states_p);
        trial_vxn(idx) = dac_n_ref.predict_output(vin_n_sampled, bit_states_n);
        trial_vdiff(idx) = trial_vxp(idx) - trial_vxn(idx);
        comparator_decisions(idx) = double((trial_vdiff(idx) + cmp_offset) > 0);
        if idx < nbits
            next_trial_state_n = comparator_decisions(idx);
        end
    end

    schedule = logic_ref.predict_frame(comparator_decisions, trial_states_n);
    final_bit_states_n = schedule.final_bit_states;
    final_bit_states_p = local_complement_states(final_bit_states_n);

    result = struct( ...
        'vin_p', vin_p, ...
        'vin_n', vin_n, ...
        'vin_p_sampled', vin_p_sampled, ...
        'vin_n_sampled', vin_n_sampled, ...
        'vxp_before_first_compare', vxp_before, ...
        'vxn_before_first_compare', vxn_before, ...
        'vdiff_before_first_compare', vdiff_before, ...
        'trial_vxp', trial_vxp, ...
        'trial_vxn', trial_vxn, ...
        'trial_vdiff', trial_vdiff, ...
        'trial_states_n', trial_states_n, ...
        'comparator_decisions', comparator_decisions, ...
        'final_bit_states_n', final_bit_states_n, ...
        'final_bit_states_p', final_bit_states_p, ...
        'result_bits', schedule.result_bits, ...
        'result_code', schedule.result_code, ...
        'phase_states', schedule.phase_states, ...
        'phase_results', schedule.phase_results);
end

function states_p = local_complement_states(states_n)
    states_p = states_n;
    for idx = 1:numel(states_n)
        if isnan(states_n(idx))
            states_p(idx) = NaN;
        elseif states_n(idx) > 0.5
            states_p(idx) = 0;
        else
            states_p(idx) = 1;
        end
    end
end
