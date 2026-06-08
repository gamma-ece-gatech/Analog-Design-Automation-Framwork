%% SC SAR DAC code-only API regression

clear; clc;

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

Fs = 10e6;
phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);

dac = SCSARDACClass("sar_dac", 4, 1e-12, phi1, phi2, 1, -1, 0);

assert(isequal(dac.bit_weights, [8 4 2 1]));
assert(isequal(dac.bit_caps, 1e-12 * [8 4 2 1]));
assert(abs(dac.dummy_cap - 1e-12) < eps);
assert(isequal(dac.get_physical_cap_array(), 1e-12 * [8 4 2 1 1]));
assert(isequaln(dac.simulink_states("1x00", 4), [1 NaN 0 0]));
assert(isequal(dac.decode_bit_states("1x00"), [1 0 -1 -1]));
assert(abs(dac.predict_reference_shift("xxxx")) < eps);
assert(abs(dac.predict_reference_shift("1xxx") - 0.5) < 1e-12);

dac.set_bit_weights([6 3 2 1]);
assert(isequal(dac.bit_caps, 1e-12 * [6 3 2 1]));
assert(abs(dac.predict_reference_shift("1xxx") - (6 / 13)) < 1e-12);

dac.set_unit_cap(2e-12);
assert(isequal(dac.bit_caps, 2e-12 * [6 3 2 1]));
assert(abs(dac.dummy_cap - 2e-12) < eps);
assert(isequal(dac.get_physical_cap_array(), 2e-12 * [6 3 2 1 1]));

fprintf('SCSARDACClass API regression passed.\n');
