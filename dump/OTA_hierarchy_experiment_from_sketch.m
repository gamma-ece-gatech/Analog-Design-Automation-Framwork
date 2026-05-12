% Sketch-first scaffold generated from a Simulink soft-cell sketch.
% This script keeps the existing script-first flow intact.
% Fill in TODO placeholders, then run the normal behavioral -> netlist -> back-annotation flow.

clear;
clc;

setup_project_environment();
load_system('analog_soft_cells');

mymodel = 'OTA_hierarchy_experiment_from_sketch';
if bdIsLoaded(mymodel)
    close_system(mymodel, 0);
end
open_system(new_system(mymodel));

%% Import notes
% NOTE: Imported front_end as HierarchyCellClass. Child soft cells should be recreated inside this container path.
% NOTE: Imported Gm1 as GmClass. Review Av/BW/load placeholders before running the generated script.
% NOTE: Imported integ1 as integIVzClass using flattened-subsystem heuristics. Review polarity and loading placeholders before running the generated script.
% NOTE: Imported in_sink as IVSink. The sink signal type is not encoded in the probe block, so the generated script leaves it explicit.
% NOTE: Imported out_sink as IVSink. The sink signal type is not encoded in the probe block, so the generated script leaves it explicit.
% NOTE: Imported sine1 as SineSource. Frequency and phase were copied from the sketch block as seed expressions.
% NOTE: The sketch is not a single chain, so the generated script will include a route plan instead of auto-generated routing calls.

%% Block-level specs imported from sketch
% HierarchyCellClass imported from sketch block 'front_end'
front_end_description = "Imported hierarchy container";
front_end = HierarchyCellClass("front_end", mymodel, front_end_description);
% NOTE: Imported front_end as HierarchyCellClass. Child soft cells should be recreated inside this container path.

% IVSink imported from sketch block 'in_sink'
in_sink_signal_type = "voltage"; % TODO
in_sink_Rload = inf; % TODO
in_sink_Cload = 0; % TODO
in_sink_differential = false; % TODO
in_sink = IVSink("in_sink", in_sink_signal_type, in_sink_Rload, in_sink_Cload, in_sink_differential, mymodel);
% NOTE: Imported in_sink as IVSink. The sink signal type is not encoded in the probe block, so the generated script leaves it explicit.

% IVSink imported from sketch block 'out_sink'
out_sink_signal_type = "voltage"; % TODO
out_sink_Rload = inf; % TODO
out_sink_Cload = 0; % TODO
out_sink_differential = false; % TODO
out_sink = IVSink("out_sink", out_sink_signal_type, out_sink_Rload, out_sink_Cload, out_sink_differential, mymodel);
% NOTE: Imported out_sink as IVSink. The sink signal type is not encoded in the probe block, so the generated script leaves it explicit.

% SineSource imported from sketch block 'sine1'
sine1_frequency = 10000*2*pi; % TODO: convert or replace with Hz-based intent if needed
sine1_phase = 0; % TODO: confirm whether this imported value is already in degrees
sine1_amplitude = 0.9;
sine1_VOCM = 0; % TODO
sine1_signal_type = "voltage"; % TODO
sine1_differential = false; % TODO
sine1 = SineSource("sine1", sine1_frequency, sine1_phase, sine1_amplitude, sine1_VOCM, sine1_signal_type, sine1_differential, mymodel);
% NOTE: Imported sine1 as SineSource. Frequency and phase were copied from the sketch block as seed expressions.

% GmClass imported from sketch block 'Gm1'
Gm1_Gm_min = 6.9115e-05; % imported seed
Gm1_Av_min = 0; % TODO
Gm1_BW_min = inf; % TODO
Gm1_expected_CL = 0; % TODO
Gm1 = GmClass("Gm1", Gm1_Gm_min, Gm1_Av_min, Gm1_BW_min, Gm1_expected_CL, front_end.get_child_path());
% NOTE: Imported Gm1 as GmClass. Review Av/BW/load placeholders before running the generated script.

% integIVzClass imported from sketch block 'integ1'
integ1_K = K; % imported seed
integ1_Av_min = 10; % TODO
integ1_fnd_min = inf; % TODO
integ1_expected_CL = 0; % TODO
integ1_differential = false; % TODO
integ1 = integIVzClass("integ1", integ1_K, integ1_Av_min, integ1_fnd_min, integ1_expected_CL, integ1_differential, front_end.get_child_path());
% NOTE: Imported integ1 as integIVzClass using flattened-subsystem heuristics. Review polarity and loading placeholders before running the generated script.

%% Hierarchy membership imported from sketch
front_end.register_children({Gm1, integ1});

%% Imported connection plan
design_connections = { ...
    struct("src", "front_end", "src_port", 1, "dst", "out_sink", "dst_port", 1), ...
    struct("src", "Gm1", "src_port", 1, "dst", "integ1", "dst_port", 1), ...
    struct("src", "sine1", "src_port", 1, "dst", "in_sink", "dst_port", 1), ...
    struct("src", "sine1", "src_port", 1, "dst", "front_end", "dst_port", 1)
};

%% Auto-generated routing calls
series_route(Gm1, 1, integ1, 1, front_end.get_child_path());
series_route(sine1, 1, in_sink, 1, mymodel);
series_route(sine1, 1, front_end, 1, mymodel);
series_route(front_end, 1, out_sink, 1, mymodel);

%% Hierarchy interfaces imported from sketch
front_end.configure_siso_interface(Gm1, 1, integ1, 1);

%% Transfer-function assembly
cell_array = {Gm1, integ1};
H = connect_route(cell_array, Gm1, 1, integ1, 1);

%% Optional push-back sync to the original sketch
sync_original_sketch = false; % set true to push resolved values back into the imported sketch
if sync_original_sketch
    sync_soft_cells_to_sketch_model("OTA_hierarchy_experiment", {front_end, in_sink, out_sink, sine1, Gm1, integ1}, true);
end

%% Next steps
% 1. Replace placeholder specs with real design targets.
% 2. Confirm routing and common-mode assumptions.
% 3. Continue with the normal behavioral validation and netlisting flow.

% close_system(mymodel);
