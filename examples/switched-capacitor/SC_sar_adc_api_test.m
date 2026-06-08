%% Complete SAR ADC code-only API regression

clear; clc;

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

adc = SCSARAdcClass("sar_adc", 4, 1e-12, 120e6, 2, 12, 1, -1, 0, [], 0, ...
    struct('phi_a', [9 10], 'phi_b', 11), 0.1, 0, "");

assert(abs(adc.logic.get_frame_rate() - 10e6) < 1);
assert(adc.compare(-0.01) == 0);
assert(adc.compare(0.01) == 1);
assert(abs(adc.dac.dummy_cap - 1e-12) < eps);
assert(abs(adc.dac.get_total_cap() - 16e-12) < eps);
assert(isequal(adc.dac.get_physical_cap_array(), 1e-12 * [8 4 2 1 1]));

res_mid = adc.predict_conversion(0);
assert(abs(res_mid.vtop_before_first_compare) < 1e-12);
assert(abs(adc.dac.predict_reference_shift("1xxx") - 0.5) < 1e-12);
assert(abs(adc.dac.predict_reference_shift("x1xx") - 0.25) < 1e-12);
assert(abs(adc.dac.predict_reference_shift("xx1x") - 0.125) < 1e-12);
assert(abs(adc.dac.predict_reference_shift("xxx1") - 0.0625) < 1e-12);
assert(abs(res_mid.trial_vtop(1) - 0.5) < 1e-12);
assert(isequal(round(res_mid.trial_vtop, 12), [0.5 0.25 0.125 0.0625]));
assert(isequal(res_mid.trial_states, [1 0 0 0]));
assert(isequal(size(res_mid.phase_states), [12 4]));
assert(isequal(res_mid.final_bit_states, res_mid.result_bits));

fprintf('SCSARAdcClass API regression passed.\n');
