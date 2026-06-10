# Entry Points Guide

This page answers a practical question:

Where should I start, depending on what I want to do in this repository?

It is meant to help new users find the active starting places quickly
without having to infer the project structure from filenames alone.

## Start By Goal

If your goal is:

- understand the framework at a high level:
  [architecture.md](architecture.md)
- see what soft cells exist and what they do:
  [soft-cells.md](soft-cells.md)
- understand the current switched-capacitor modeling path:
  [switched-capacitor-modeling.md](switched-capacitor-modeling.md)
- understand the designer workflow and stage handoffs:
  [workflows/README.md](workflows/README.md)
- start from a Simulink sketch and generate a script scaffold:
  [workflows/sketch-first-mode.md](workflows/sketch-first-mode.md)
- study the main two-stage amplifier example:
  [Amplifier_two_stage_sample_script.m](../Amplifier_two_stage_sample_script.m)
- study the Miller and nested-Miller OTA family example:
  [Amplifier_miller_ota_family_sample_script.m](../Amplifier_miller_ota_family_sample_script.m)
- test `SCOTAEquivalent` on the active Miller OTA family:
  [SC_miller_ota_equivalent_experiment.m](../examples/experiments/SC_miller_ota_equivalent_experiment.m)
- study an active filter example:
  [Analog_filter_sample_script.m](../Analog_filter_sample_script.m)
- study a delta-sigma example:
  [CTMOD1_sample_script.m](../CTMOD1_sample_script.m)
- study the current switched-capacitor option-2 example:
  [SC_two_th_option2_sample_script.m](../examples/switched-capacitor/SC_two_th_option2_sample_script.m)
- study simultaneous sampling followed by charge sharing:
  [SC_phi1_dual_sample_phi2_share_sample_script.m](../examples/switched-capacitor/SC_phi1_dual_sample_phi2_share_sample_script.m)
- inspect how soft cells are defined:
  [class_constructors](../analog_auto_functions/class_constructors)
- inspect how blocks are connected into systems:
  [soft_cell_routers](../analog_auto_functions/soft_cell_routers)
- inspect how circuit artifacts are generated:
  [netlist_automation](../analog_auto_functions/netlist_automation)
- inspect sizing logic and topology evaluation:
  [gmID_sizing_scripts](../analog_auto_functions/gmID_sizing_scripts)

## Recommended First Path For New Users

If you are new to the repository, this is the most useful reading order:

1. read [architecture.md](architecture.md)
2. read [soft-cells.md](soft-cells.md)
3. read [workflows/README.md](workflows/README.md)
4. if you care about sampled-data work, read [switched-capacitor-modeling.md](switched-capacitor-modeling.md)
5. open [Amplifier_two_stage_sample_script.m](../Amplifier_two_stage_sample_script.m)
6. then open [Amplifier_miller_ota_family_sample_script.m](../Amplifier_miller_ota_family_sample_script.m)
7. if you care about sampled-data OTA reuse, open [SC_miller_ota_equivalent_experiment.m](../examples/experiments/SC_miller_ota_equivalent_experiment.m)
8. trace [GmClass.m](../analog_auto_functions/class_constructors/GmClass.m), [integIVzClass.m](../analog_auto_functions/class_constructors/integIVzClass.m), [RCFBShuntShuntClass.m](../analog_auto_functions/class_constructors/RCFBShuntShuntClass.m), [series_route.m](../analog_auto_functions/soft_cell_routers/series_route.m), and [connect_route.m](../analog_auto_functions/soft_cell_routers/connect_route.m)

That path gives the clearest first tour of the active framework flow.

## Top-Level Script Entry Points

These are the most visible example entry points at the repository root.

| Entry point | Type | Purpose | Current status | When to use it |
| --- | --- | --- | --- | --- |
| [Amplifier_two_stage_sample_script.m](../Amplifier_two_stage_sample_script.m) | example script | two-stage Miller OTA flow from behavioral assembly through netlisting and back-annotation | primary active example | first example for most new users |
| [Amplifier_miller_ota_family_sample_script.m](../Amplifier_miller_ota_family_sample_script.m) | example script | behavioral comparison of two-stage and three-stage Miller OTA families using explicit feedback shells | active reference example | when comparing OTA architecture variants before circuit generation |
| [Analog_filter_sample_script.m](../Analog_filter_sample_script.m) | example script | active-filter assembly and comparison across multiple topologies | active reference example | when studying RC summing cells, active gain cells, and multi-loop filter assembly |
| [CTMOD1_sample_script.m](../CTMOD1_sample_script.m) | example script | continuous-time delta-sigma model construction and transient evaluation | active reference example | when studying mixed analog-digital system assembly, comparators, and DAC/comparator interaction |

## Implementation Entry Points By Layer

These are the most useful directories and functions once you move past the
top-level examples.

### Documentation Layer

- [architecture.md](architecture.md):
  system overview
- [soft-cells.md](soft-cells.md):
  soft-cell catalog
- [switched-capacitor-modeling.md](switched-capacitor-modeling.md):
  current SC modeling guide and class-role overview
- [workflows/README.md](workflows/README.md):
  workflow index
- [workflows/sketch-first-mode.md](workflows/sketch-first-mode.md):
  optional sketch-to-script import flow

### Soft-Cell Definition Layer

- [class_constructors](../analog_auto_functions/class_constructors):
  the main place to inspect how soft cells are instantiated, parameterized,
  and given behavioral meaning

Useful first files:

- [GmClass.m](../analog_auto_functions/class_constructors/GmClass.m)
- [integIVzClass.m](../analog_auto_functions/class_constructors/integIVzClass.m)
- [ActiveAvClass.m](../analog_auto_functions/class_constructors/ActiveAvClass.m)
- [CurrentSumClass.m](../analog_auto_functions/class_constructors/CurrentSumClass.m)
- [import_simulink_softcell_sketch.m](../analog_auto_functions/sketch_first/import_simulink_softcell_sketch.m)
- [generate_route_plan_from_spec.m](../analog_auto_functions/sketch_first/generate_route_plan_from_spec.m)
- [generate_connect_plan_from_spec.m](../analog_auto_functions/sketch_first/generate_connect_plan_from_spec.m)

### Routing And System Assembly Layer

- [soft_cell_routers](../analog_auto_functions/soft_cell_routers):
  the main place to inspect how independent blocks become a connected
  system

Useful first files:

- [series_route.m](../analog_auto_functions/soft_cell_routers/series_route.m)
- [connect_route.m](../analog_auto_functions/soft_cell_routers/connect_route.m)

### Sizing And Topology Evaluation Layer

- [gmID_sizing_scripts](../analog_auto_functions/gmID_sizing_scripts):
  the main place to inspect how active cells choose or evaluate candidate
  circuit topologies

This layer is especially relevant if you want to understand how a soft cell
turns a behavioral target into an estimated transistor-level
implementation.

### Netlisting And Simulation Layer

- [netlist_automation](../analog_auto_functions/netlist_automation):
  the main place to inspect how the framework creates Spectre and OCEAN
  artifacts

Useful subdirectories:

- [netlisting_scripts](../analog_auto_functions/netlist_automation/netlisting_scripts)
- [simulation_scripts](../analog_auto_functions/netlist_automation/simulation_scripts)
- [post_extract_scripts](../analog_auto_functions/netlist_automation/post_extract_scripts)

Useful first files:

- [netlist_top_level_gen.m](../analog_auto_functions/netlist_automation/netlisting_scripts/netlist_top_level_gen.m)
- [netlist_soft_cell_gen.m](../analog_auto_functions/netlist_automation/netlisting_scripts/netlist_soft_cell_gen.m)
- [generate_shellscript.m](../analog_auto_functions/netlist_automation/generate_shellscript.m)

## What New Users Can Ignore At First

Not every top-level folder is equally useful for onboarding.

- [legacy_code](../legacy_code):
  older material that is probably not the best first stop unless you are
  tracing historical implementations
- [slprj](../slprj):
  generated Simulink build artifacts (git-ignored)
- [models](../models):
  generated Simulink models written by the example scripts at run time
  (contents git-ignored; the scripts are the source of truth)
- [dump](../dump):
  scratch outputs from running scripts (git-ignored; a few committed
  reference artifacts remain and are linked from the workflow docs)
- [mask_icons](../mask_icons):
  visual assets, not a workflow entry point
- [local_xterm](../local_xterm):
  support material, not a primary conceptual entry point

The dated scripts under [../examples/testbenches](../examples/testbenches)
and the supporting experiments under
[../examples/experiments](../examples/experiments) are better treated as
exploratory or reference material than as primary onboarding entry points.

The switched-capacitor sample scripts and their paired Simulink artifacts
now live under
[../examples/switched-capacitor](../examples/switched-capacitor) so the
repository root stays focused on the four most active top-level examples.

## Practical Scope Notes

This guide focuses on active starting places, not every file worth reading.

In particular:

- the root sample scripts are the clearest behavior-to-circuit examples
- the constructor, router, and netlisting directories are the main
  implementation entry layers
- many flows still assume local MATLAB setup, Simulink access, and a remote
  Cadence execution environment

That means the best entry point depends on whether the reader is trying to
understand:

- concepts
- available blocks
- workflow stages
- example systems
- implementation internals
