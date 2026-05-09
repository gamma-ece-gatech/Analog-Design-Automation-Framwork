# Entry Points Guide

This page answers a practical question:

Where should I start, depending on what I want to do in this repository?

It is meant to help new users find the active starting places quickly
without having to infer the project structure from filenames alone.

## Start By Goal

If your goal is:

- understand the framework at a high level:
  [architecture.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/architecture.md)
- see what soft cells exist and what they do:
  [soft-cells.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/soft-cells.md)
- understand the designer workflow and stage handoffs:
  [workflows/README.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/README.md)
- study the main two-stage amplifier example:
  [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m)
- study an active filter example:
  [Analog_filter_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Analog_filter_sample_script.m)
- study a delta-sigma example:
  [CTMOD1_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/CTMOD1_sample_script.m)
- inspect how soft cells are defined:
  [class_constructors](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors)
- inspect how blocks are connected into systems:
  [soft_cell_routers](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers)
- inspect how circuit artifacts are generated:
  [netlist_automation](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation)
- inspect sizing logic and topology evaluation:
  [gmID_sizing_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/gmID_sizing_scripts)

## Recommended First Path For New Users

If you are new to the repository, this is the most useful reading order:

1. read [architecture.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/architecture.md)
2. read [soft-cells.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/soft-cells.md)
3. read [workflows/README.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/README.md)
4. open [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m)
5. trace [GmClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/GmClass.m), [integIVzClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/integIVzClass.m), [series_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/series_route.m), and [connect_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/connect_route.m)

That path gives the clearest first tour of the active framework flow.

## Top-Level Script Entry Points

These are the most visible example entry points at the repository root.

| Entry point | Type | Purpose | Current status | When to use it |
| --- | --- | --- | --- | --- |
| [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m) | example script | two-stage Miller OTA flow from behavioral assembly through netlisting and back-annotation | primary active example | first example for most new users |
| [Analog_filter_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Analog_filter_sample_script.m) | example script | active-filter assembly and comparison across multiple topologies | active reference example | when studying RC summing cells, active gain cells, and multi-loop filter assembly |
| [CTMOD1_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/CTMOD1_sample_script.m) | example script | continuous-time delta-sigma model construction and transient evaluation | active reference example | when studying mixed analog-digital system assembly, comparators, and DAC/comparator interaction |

## Implementation Entry Points By Layer

These are the most useful directories and functions once you move past the
top-level examples.

### Documentation Layer

- [architecture.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/architecture.md):
  system overview
- [soft-cells.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/soft-cells.md):
  soft-cell catalog
- [workflows/README.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/README.md):
  workflow index

### Soft-Cell Definition Layer

- [class_constructors](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors):
  the main place to inspect how soft cells are instantiated, parameterized,
  and given behavioral meaning

Useful first files:

- [GmClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/GmClass.m)
- [integIVzClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/integIVzClass.m)
- [ActiveAvClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/ActiveAvClass.m)
- [CurrentSumClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/CurrentSumClass.m)

### Routing And System Assembly Layer

- [soft_cell_routers](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers):
  the main place to inspect how independent blocks become a connected
  system

Useful first files:

- [series_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/series_route.m)
- [connect_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/connect_route.m)

### Sizing And Topology Evaluation Layer

- [gmID_sizing_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/gmID_sizing_scripts):
  the main place to inspect how active cells choose or evaluate candidate
  circuit topologies

This layer is especially relevant if you want to understand how a soft cell
turns a behavioral target into an estimated transistor-level
implementation.

### Netlisting And Simulation Layer

- [netlist_automation](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation):
  the main place to inspect how the framework creates Spectre and OCEAN
  artifacts

Useful subdirectories:

- [netlisting_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts)
- [simulation_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/simulation_scripts)
- [post_extract_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/post_extract_scripts)

Useful first files:

- [netlist_top_level_gen.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_top_level_gen.m)
- [netlist_soft_cell_gen.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_soft_cell_gen.m)
- [generate_shellscript.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/generate_shellscript.m)

## What New Users Can Ignore At First

Not every top-level folder is equally useful for onboarding.

- [legacy_code](/Users/sli767/Documents/Analog-Design-Automation-Framwork/legacy_code):
  older material that is probably not the best first stop unless you are
  tracing historical implementations
- [slprj](/Users/sli767/Documents/Analog-Design-Automation-Framwork/slprj):
  generated Simulink build artifacts
- [mask_icons](/Users/sli767/Documents/Analog-Design-Automation-Framwork/mask_icons):
  visual assets, not a workflow entry point
- [local_xterm](/Users/sli767/Documents/Analog-Design-Automation-Framwork/local_xterm):
  support material, not a primary conceptual entry point

The dated `testbench_*.m` files at the repository root are better treated as
exploratory or reference scripts than as primary onboarding entry points.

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
