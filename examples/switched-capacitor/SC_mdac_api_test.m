%% SC MDAC code-only API regression

clear; clc;

repo_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(repo_root, 'analog_auto_functions')));
cfg = setup_project_environment(repo_root); %#ok<NASGU>

Fs = 10e6;
phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.50, 0.05);

unit_cap = 1e-12;
sample_caps = SCMdacClass.binary_weighted_caps(4, unit_cap);
ota_ref = IdealGmClass("ota_mdac_ideal", 100e-6, 100e3, 1e-12, "");
ota_eq = SCOTAEquivalent.from_ideal_gm(ota_ref, 0);
mdac = SCMdacClass("mdac", ota_eq, sample_caps, 8e-12, 0, ...
    phi1, phi2, 1, -1, 0, 0, 0, "", "event", "dominant_pole", true);

assert(isequal(sample_caps, unit_cap * [8 4 2 1 1]));
assert(isequal(mdac.get_physical_cap_array(), unit_cap * [8 4 2 1 1]));
assert(mdac.get_code_cap_count() == 4);
assert(isequal(mdac.get_dummy_cap_indices(), 5));
assert(isequal(mdac.decode_top_plate_voltages(8), [1 -1 -1 -1 0]));
assert(abs(mdac.predict_vdac(8) - (1 / 16)) < 1e-12);

fprintf('SCMdacClass API regression passed.\n');
