# Sketch-First Mode

This page documents the **sketch-first flow** for the framework.

It is an optional onboarding path, not a replacement for the existing
script-first flow.

In practice, this means:

- start from a Simulink sketch first
- import that sketch into a design spec
- generate a MATLAB script scaffold
- optionally push resolved values back into the original sketch
- continue with the normal script-driven flow

## What It Is

In the default active flow, a designer writes a top-level `.m` script,
instantiates soft-cell objects, and lets that script build the Simulink
model programmatically.

Sketch-first flow adds a second entry path:

1. build a rough Simulink sketch first
2. import that sketch into a structured design spec
3. generate a MATLAB script scaffold from the imported sketch
4. optionally push resolved values back into the original sketch
5. finish block specs and continue with the normal flow

The important boundary is:

- the Simulink sketch is a topology and parameter seed
- the generated MATLAB script remains the main handoff artifact for the
  existing behavioral, netlisting, and back-annotation flow
- after the script resolves object values, a push-back sync can update the
  original sketch model for supported blocks

## Flow At A Glance

```mermaid
flowchart LR
    A["User Draws Simulink Sketch
    sources
    soft cells
    probes
    optional hierarchy"] --> B["import_simulink_softcell_sketch(...)"]
    B --> C["Design Spec
    normalized blocks
    hierarchy metadata
    connection graph"]
    C --> D["Planning Helpers
    generate_route_plan_from_spec
    generate_connect_plan_from_spec"]
    D --> E["Generated MATLAB Script Scaffold
    constructors
    series_route calls
    connect_route scaffold"]
    E --> E2["Optional Push-Back Sync
    sync_soft_cells_to_sketch_model"]
    E2 --> A
    E --> F["User Finishes Specs
    gain
    bandwidth
    load
    common-mode"]
    F --> G["Normal Script-First Flow
    validation
    netlisting
    back-annotation"]
```

## Why It Exists

This mode is meant to make the framework easier to approach when a user is
more comfortable drawing the signal path than writing the script from
scratch.

It is especially useful for:

- early architecture sketching
- onboarding new users
- translating a visual idea into the current script-driven flow

## Static Workflow

This flow is meant to be runnable directly by a user.

It does not assume that an agent is present to finish the routing by hand.

The import layer now has explicit helpers for:

- importing the model into a normalized spec
- generating a routing plan
- generating a `connect_route(...)` plan
- pushing resolved soft-cell values back into the original sketch
- emitting the script scaffold from those plans

That means a user can run the flow either interactively in MATLAB or in a
batch job.

Interactive use:

```matlab
setup_project_environment();
spec = import_simulink_softcell_sketch("my_sketch_model", "my_sketch_import.m");
```

Batch use:

```bash
/Applications/MATLAB_R2025b.app/bin/matlab -batch "addpath(genpath(fullfile(pwd,'analog_auto_functions'))); addpath(fullfile(pwd,'analog_soft_cell_library')); setup_project_environment; import_simulink_softcell_sketch('my_sketch_model', 'my_sketch_import.m');"
```

## Current Helper Functions

The first implementation lives under
[analog_auto_functions/sketch_first](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first).

Main entry points:

- [import_simulink_softcell_sketch.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/import_simulink_softcell_sketch.m)
- [extract_softcell_graph.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/extract_softcell_graph.m)
- [simulink_block_to_softcell_spec.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/simulink_block_to_softcell_spec.m)
- [generate_route_plan_from_spec.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/generate_route_plan_from_spec.m)
- [generate_connect_plan_from_spec.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/generate_connect_plan_from_spec.m)
- [sync_soft_cells_to_sketch_model.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/sync_soft_cells_to_sketch_model.m)
- [generate_m_script_from_spec.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/sketch_first/generate_m_script_from_spec.m)

Rough responsibility split:

- `import_simulink_softcell_sketch(...)`: top-level user entry point
- `extract_softcell_graph(...)`: recover blocks, hierarchy, and raw
  connections from the model
- `simulink_block_to_softcell_spec(...)`: map one model block into a
  soft-cell-oriented import record
- `generate_route_plan_from_spec(...)`: build static `series_route(...)`
  and hierarchy-interface actions
- `generate_connect_plan_from_spec(...)`: choose the active AC path and
  emit the `connect_route(...)` scaffold
- `sync_soft_cells_to_sketch_model(...)`: push resolved object values back
  into an existing sketch model
- `generate_m_script_from_spec(...)`: write the MATLAB script scaffold

Typical use:

```matlab
spec = import_simulink_softcell_sketch("my_sketch_model", "my_sketch_import.m");
```

That call:

- reads the top-level blocks and connections in `my_sketch_model`
- normalizes supported blocks into a design spec
- derives routing and AC-assembly scaffolds
- writes a script scaffold to `my_sketch_import.m`

The generated scaffold also includes an optional section like:

```matlab
sync_original_sketch = false;
if sync_original_sketch
    sync_soft_cells_to_sketch_model("my_sketch_model", {...}, true);
end
```

This lets the user run the resolved script flow first and then update the
original sketch model from the actual soft-cell object state.

## Current Scope

The first version is intentionally conservative.

Supported imported blocks today:

- `simulink/Sources/Sine Wave` as `SineSource`
- `simulink/Sources/Constant` as `ConstSource`
- `analog_soft_cells/Transconductance` as `GmClass`
- `analog_soft_cells/Transimpedance` as `RmClass`
- `analog_soft_cells/Current-Voltage Probe` as `IVSink`

Supported with explicit block-tag override:

- `softcell:integIVzClass`
- `softcell:HierarchyCellClass`

The importer will now generate:

- `series_route(...)` calls for recovered static connections
- hierarchy membership and `configure_siso_interface(...)` calls when a
  supported hierarchy container is detected
- a best-effort `connect_route(...)` scaffold for the active AC path
- an optional push-back sync section for the original sketch model

If the sketch has:

- ambiguous blocks
- branching
- merging
- feedback
- unsupported library components

the generated script keeps those connections as an explicit route plan and
leaves TODOs instead of over-guessing.

## Tag Overrides For Ambiguous Blocks

Some library blocks are too generic to map safely into one constructor.

The main current example is the `analog_soft_cells/Integrator` library
block, which can correspond to multiple soft-cell classes depending on the
intended signal types and modeling assumptions.

For those cases, set the Simulink block `Tag` to an explicit class hint,
for example:

```text
softcell:integIVzClass
```

This tells the importer which constructor scaffold to emit.

## Validated Examples

The current implementation has been exercised against these repository
models:

- [OTA_sample_design.slx](/Users/sli767/Documents/Analog-Design-Automation-Framwork/examples/sketches/OTA_sample_design.slx)
- [OTA_hierarchy_experiment.slx](/Users/sli767/Documents/Analog-Design-Automation-Framwork/examples/sketches/OTA_hierarchy_experiment.slx)

Generated scaffolds:

- [dump/OTA_sample_design_from_sketch.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/dump/OTA_sample_design_from_sketch.m)
- [dump/OTA_hierarchy_experiment_from_sketch.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/dump/OTA_hierarchy_experiment_from_sketch.m)

Those examples validate that the flow can currently recover:

- flat OTA routing
- hierarchy-container preservation
- `series_route(...)` scaffolding
- `connect_route(...)` scaffolding for the active OTA path
- push-back sync into the original flat OTA sketch

## Recommended Workflow

1. Create a sketch using supported soft-cell library blocks.
2. Add explicit `Tag` overrides where the block type is ambiguous.
3. Run `import_simulink_softcell_sketch(...)`.
4. Open the generated `.m` scaffold.
5. Replace placeholder specs with real design targets.
6. Confirm routing and common-mode assumptions.
7. If useful, enable push-back sync and update the original sketch.
8. Continue with the normal behavioral validation and netlisting flow.

## Current Limitations

- not every library component can be imported automatically yet
- the generated script is a scaffold, not a finalized design script
- behavioral intent that is not encoded in the sketch still needs to be
  filled in manually
- some saved models still expose symbolic internal values rather than
  resolved numeric seeds, such as `K` in an imported integrator
- the chosen `connect_route(...)` path is a best-effort static heuristic,
  so unusual multi-loop systems should still be reviewed by the user
- push-back sync is currently limited to the supported imported block set
  and does not yet guarantee full round-trip fidelity for arbitrary
  Simulink edits outside that subset

This is deliberate.

The goal of the current version is to make sketch-first onboarding easier
without weakening the current script-first workflow that already drives the
rest of the framework.
