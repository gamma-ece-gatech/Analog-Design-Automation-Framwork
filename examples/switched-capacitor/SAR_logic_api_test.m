%% SAR logic code-only API regression

clear; clc;

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

B = 4;
N = 12;
Fs = 120e6;
sample_phase_count = 2;
custom = struct('phi_a', [9 10], 'phi_b', 11);

logic = SARLogicClass("sar_logic", B, N, Fs, sample_phase_count, custom);

assert(abs(logic.get_frame_rate() - 10e6) < 1);
assert(isequal(logic.sample_phase_indices, [1 2]));
assert(logic.redistribute_phase_index == 3);
assert(isequal(logic.trial_phase_indices, 4:7));
assert(isequal(logic.get_unused_phase_indices(), [8 12]));
assert(isequal(logic.get_custom_phase_names(), ["phi_a" "phi_b"]));

clocks = logic.get_phase_clocks();
assert(numel(clocks) == N);
assert(abs(clocks{1}.Fs - Fs / N) < 1);
assert(abs(clocks{2}.phase_offset - 1 / N) < eps);

redistribute = logic.get_phase_outputs(3);
assert(redistribute.phi_redistribute && ~redistribute.phi_comp);

trial_msb = logic.get_phase_outputs(4);
assert(trial_msb.phi_comp && trial_msb.trial_bit == B);

custom_a = logic.get_phase_outputs(9);
assert(custom_a.custom.phi_a && ~custom_a.custom.phi_b);

frame = logic.predict_frame([1 0 1 1]);
assert(isequaln(frame.phase_states(3, :), [NaN NaN NaN NaN]));
assert(isequaln(frame.phase_states(4, :), [1 NaN NaN NaN]));
assert(isequal(frame.final_bit_states, [1 0 1 1]));
assert(frame.result_code == 11);

local_expect_error(@() SARLogicClass("bad_n", B, B + 4, Fs, 1), ...
    "SARLogicClass:insufficientPhases");
local_expect_error(@() SARLogicClass("bad_count", B, B + 5, Fs, 5), ...
    "SARLogicClass:phaseCountMismatch");
local_expect_error(@() SARLogicClass("bad_overlap", B, N, Fs, 2, struct('phi_a', 7)), ...
    "SARLogicClass:reservedPhaseConflict");
local_expect_error(@() SARLogicClass("bad_duplicate", B, N, Fs, 2, ...
    struct('phi_a', 9, 'phi_b', 9)), "SARLogicClass:duplicatePhaseAssignment");

fprintf('SARLogicClass API regression passed.\n');

function local_expect_error(action, expected_id)
try
    action();
catch err
    assert(string(err.identifier) == expected_id);
    return
end
error("SAR_logic_api_test:missingError", "Expected error %s was not raised.", expected_id);
end
