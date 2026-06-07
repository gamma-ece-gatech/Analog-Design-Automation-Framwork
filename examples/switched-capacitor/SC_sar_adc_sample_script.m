%% Complete SC SAR ADC behavioral sample
% This script closes SARLogicClass and SCSARDACClass with an ideal
% comparator and checks the full conversion loop in MATLAB and Simulink.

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
custom_phases = struct('phi_a', [9 10], 'phi_b', 11);
vin_samples = [-0.85 -0.35 -0.05 0.18 0.42 0.71];
pts_per_slot = 18;

adc_ref = SCSARAdcClass("sar_adc_ref", nbits, unit_cap, Fs, sample_phase_count, ...
    Nphases, vrefp, vrefn, vcm, [], 0, custom_phases, phase_nonoverlap, 0, "");

frame_rate = adc_ref.logic.get_frame_rate();
Tframe = 1 / frame_rate;
num_frames = numel(vin_samples);
Tstop = num_frames * Tframe;
t_sim = 0:Tframe/(Nphases * pts_per_slot):Tstop;

vin_plot = zeros(size(t_sim));
code_ref_plot = zeros(size(t_sim));
done_ref_plot = zeros(size(t_sim));
cmp_ref_plot = zeros(size(t_sim));
vtop_ref_plot = zeros(size(t_sim));

conversion_results = cell(1, num_frames);
for idx = 1:num_frames
    conversion_results{idx} = adc_ref.predict_conversion(vin_samples(idx));
end

for k = 1:numel(t_sim)
    t_now = min(t_sim(k), Tstop - eps);
    frame_idx = min(floor(t_now / Tframe) + 1, num_frames);
    t_local = t_now - (frame_idx - 1) * Tframe;
    phase_index = floor(mod(t_local * Fs, Nphases)) + 1;
    phase_info = adc_ref.logic.get_phase_outputs(phase_index);
    result = conversion_results{frame_idx};

    vin_plot(k) = vin_samples(frame_idx);

    if phase_info.phi_comp
        trial_position = nbits - phase_info.trial_bit + 1;
        vtop_ref_plot(k) = result.trial_vtop(trial_position);
        cmp_ref_plot(k) = result.comparator_decisions(trial_position);
    elseif phase_info.phi_redistribute
        vtop_ref_plot(k) = result.vtop_before_first_compare;
        cmp_ref_plot(k) = cmp_ref_plot(max(k - 1, 1));
    elseif phase_index > adc_ref.logic.trial_phase_indices(end)
        vtop_ref_plot(k) = adc_ref.dac.predict_output(result.vin_sampled, result.final_bit_states);
        cmp_ref_plot(k) = cmp_ref_plot(max(k - 1, 1));
    else
        vtop_ref_plot(k) = 0;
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
update_sc_soft_cell_library();

mymodel = "SC_sar_adc_sample";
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

logic1 = SARLogicClass("logic1", nbits, Nphases, Fs, sample_phase_count, custom_phases, mymodel, phase_nonoverlap);
set_param(logic1.get_block_path(), 'Position', [220 60 450 330]);

dac1 = SCSARDACClass("dac1", nbits, unit_cap, logic1.phase_clocks{1}, ...
    logic1.phase_clocks{logic1.redistribute_phase_index}, ...
    vrefp, vrefn, vcm, [], 0, 0, mymodel, "event");
set_param(dac1.get_block_path(), 'Position', [520 120 730 250]);

phi1_lv = ClockPhaseClass("phi_lv_sample", frame_rate, ...
    sample_phase_count / Nphases, 0, phase_nonoverlap / Nphases);
phi2_lv = ClockPhaseClass("phi_lv_convert", frame_rate, ...
    (Nphases - sample_phase_count) / Nphases, ...
    sample_phase_count / Nphases, phase_nonoverlap / Nphases);
lv1 = SCLVShift1Class("lv_shift1", unit_cap, unit_cap, ...
    phi1_lv, phi1_lv, phi2_lv, mymodel, 0, 0, "event");
set_param(lv1.get_block_path(), 'Position', [770 112 980 282]);

add_block('simulink/Logic and Bit Operations/Logical Operator', mymodel + "/phi_convert_or");
set_param(mymodel + "/phi_convert_or", 'Operator', 'OR', 'Inputs', '2', ...
    'Position', [470 208 515 252]);

add_block('simulink/Logic and Bit Operations/Relational Operator', mymodel + "/cmp_ideal");
set_param(mymodel + "/cmp_ideal", 'Operator', '>');
set_param(mymodel + "/cmp_ideal", 'Position', [1040 138 1100 182]);
add_block('simulink/Sources/Constant', mymodel + "/vcm_cmp");
set_param(mymodel + "/vcm_cmp", 'Value', '0', 'Position', [1000 210 1055 240]);
add_block('simulink/Sources/Constant', mymodel + "/lv_zero");
set_param(mymodel + "/lv_zero", 'Value', '0', 'Position', [720 305 775 335]);
sc_add_toworkspace(mymodel, "code_mon", "code_mon", [500 18 620 48]);
sc_add_toworkspace(mymodel, "done_mon", "done_mon", [500 318 620 348]);
sc_add_toworkspace(mymodel, "vtop_mon", "vtop_mon", [760 98 880 128]);
sc_add_toworkspace(mymodel, "cmp_mon", "cmp_mon", [900 138 1020 168]);

add_line(mymodel, 'vin_src/1', 'dac1/1');
add_line(mymodel, 'logic1/5', 'dac1/2');
add_line(mymodel, 'logic1/2', 'dac1/3');
add_line(mymodel, 'logic1/3', 'phi_convert_or/1');
add_line(mymodel, 'logic1/4', 'phi_convert_or/2');
add_line(mymodel, 'phi_convert_or/1', 'dac1/4');
add_line(mymodel, 'phi_convert_or/1', 'logic1/2');
add_line(mymodel, 'dac1/1', 'lv_shift1/1');
add_line(mymodel, 'lv_zero/1', 'lv_shift1/2');
add_line(mymodel, 'lv_zero/1', 'lv_shift1/3');
add_line(mymodel, 'lv_zero/1', 'lv_shift1/4');
add_line(mymodel, 'lv_zero/1', 'lv_shift1/5');
add_line(mymodel, 'logic1/2', 'lv_shift1/6');
add_line(mymodel, 'logic1/2', 'lv_shift1/7');
add_line(mymodel, 'phi_convert_or/1', 'lv_shift1/8');
add_line(mymodel, 'lv_shift1/1', 'vtop_mon/1');
add_line(mymodel, 'lv_shift1/1', 'cmp_ideal/1');
add_line(mymodel, 'vcm_cmp/1', 'cmp_ideal/2');
add_line(mymodel, 'cmp_ideal/1', 'logic1/1');
add_line(mymodel, 'cmp_ideal/1', 'cmp_mon/1');
add_line(mymodel, 'logic1/7', 'code_mon/1');
add_line(mymodel, 'logic1/9', 'done_mon/1');

Simulink.BlockDiagram.arrangeSystem(mymodel);
save_system(mymodel, fullfile(repo_root, mymodel + ".slx"));

%% RUN
simout = sim(mymodel, ...
    'StopTime', num2str(Tstop), ...
    'OutputOption', 'SpecifiedOutputTimes', ...
    'OutputTimes', 't_sim');

code_data = simout.get('code_mon');
done_data = simout.get('done_mon');
vtop_data = simout.get('vtop_mon');

t_out = code_data.time;
code_sim = code_data.signals.values;
done_sim = done_data.signals.values;
vtop_sim = vtop_data.signals.values;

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
fprintf('Reference frame codes: %s\n', mat2str(reference_codes));
fprintf('Simulink frame codes: %s\n', mat2str(final_codes));
assert(isequal(final_codes, reference_codes), ...
    "Simulink SAR ADC final frame codes did not match code-only reference.");

%% PLOT
fig = figure('Visible', 'on');
yyaxis left;
hold on;
stairs(t_sim, vin_plot, 'LineWidth', 1.2);
plot(t_sim, vtop_ref_plot, '--', 'LineWidth', 1.2);
plot(t_out, vtop_sim, 'LineWidth', 1.4);
xlabel('Time (s)');
ylabel('Voltage (V)');

yyaxis right;
stairs(t_sim, code_ref_plot / max(reference_codes), ':', 'LineWidth', 1.0);
stairs(t_out, code_sim / max(reference_codes), 'LineWidth', 1.2);
stairs(t_out, done_sim, '-.', 'LineWidth', 1.0);
ylabel('Normalized code / done');
ylim([-0.05 1.05]);

title('Complete Behavioral SC SAR ADC');
legend('Input staircase', 'Reference Vtop', 'Simulink Vtop', ...
    'Reference code', 'Simulink code', 'done', 'Location', 'best');
grid on;
hold off;

plot_path = fullfile(cfg.paths.dump_dir, 'sc_sar_adc_sample_response.png');
fig_path = fullfile(cfg.paths.dump_dir, 'sc_sar_adc_sample_response.fig');
drawnow;
saveas(gcf, plot_path);
savefig(fig, fig_path);
if ~isfile(plot_path)
    print(gcf, plot_path, '-dpng', '-r150');
end

fprintf('Saved Simulink model to %s\n', fullfile(repo_root, mymodel + ".slx"));
fprintf('Saved transient plot to %s\n', plot_path);
fprintf('Saved MATLAB figure to %s\n', fig_path);
fprintf('Reference codes = %s\n', mat2str(reference_codes));
fprintf('Simulink codes = %s\n', mat2str(final_codes));
