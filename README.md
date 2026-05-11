# Analog Design Automation Framework

This repository is an analog design automation framework built around a
soft-cell abstraction.

The core idea is:

1. assemble a system from reusable behavioral analog building blocks
2. predict behavior quickly in MATLAB and Simulink
3. generate circuit-level netlists and simulation scripts
4. run circuit simulation
5. back-annotate extracted results into the original model

The documentation in this repository is currently focused on making the
active workflows, entry points, and soft-cell library easier to understand
and use.

## What Is Here

- behavioral analog building blocks implemented as MATLAB classes
- routing logic to connect those blocks into complete systems
- sizing and topology-selection helpers
- netlist and simulation-script generation for Spectre and OCEAN
- post-extraction helpers for back-annotation
- example top-level design scripts

## Start Here

If you are new to the repository, use this order:

1. [Architecture Overview](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/architecture.md)
2. [Soft-Cell Catalog](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/soft-cells.md)
3. [Entry Points Guide](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/entry-points.md)
4. [Workflow Guides](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/README.md)
5. [Environment Configuration](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/environment.md)
6. [Development Log](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/development-log.md)
7. [Two-Stage Amplifier Sample Script](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m)

## Main Documentation

- [docs/architecture.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/architecture.md):
  high-level framework structure and main layers
- [docs/soft-cells.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/soft-cells.md):
  current soft-cell catalog and usage guidance
- [docs/entry-points.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/entry-points.md):
  where to start by goal
- [docs/workflows/README.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/README.md):
  workflow index and designer-centered process docs
- [docs/environment.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/environment.md):
  committed defaults and local override points for machine-specific setup
- [docs/development-log.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/development-log.md):
  major milestones in the local repository history

## Main Example Entry Points

- [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m):
  primary active example for behavioral assembly, netlisting, and
  back-annotation
- [Analog_filter_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Analog_filter_sample_script.m):
  active filter example with multiple topologies
- [CTMOD1_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/CTMOD1_sample_script.m):
  continuous-time delta-sigma example

## Repository Structure

- [analog_auto_functions](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions):
  main implementation code
- [analog_auto_functions/class_constructors](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors):
  soft-cell definitions
- [analog_auto_functions/soft_cell_routers](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers):
  system assembly and routing
- [analog_auto_functions/gmID_sizing_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/gmID_sizing_scripts):
  sizing and topology evaluation helpers
- [analog_auto_functions/netlist_automation](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation):
  netlisting, simulation-script generation, and post-extraction helpers
- [analog_soft_cell_library](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_soft_cell_library):
  Simulink soft-cell library
- [gmID_automation](/Users/sli767/Documents/Analog-Design-Automation-Framwork/gmID_automation):
  characterization data and related automation support
- [docs](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs):
  documentation

## Current Workflow Model

The active documentation now describes the framework in three major stages:

1. build the behavioral model
2. create circuit-level artifacts
3. back-annotate and refine

The most concrete worked example is the two-stage OTA flow documented in:

- [docs/workflows/framework-workflow.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/framework-workflow.md)
- [docs/workflows/two-stage-amplifier.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/two-stage-amplifier.md)

## Environment Assumptions

This repository should currently be treated as an active research/design
framework, not a polished turnkey package.

Many of the existing example flows assume:

- MATLAB
- Simulink
- local machine-specific settings through the config layer
- a Cadence Spectre environment
- OCEAN
- SSH/SCP access to a remote Linux execution environment

The default PDK used by new soft-cell objects is also selected through the
config layer.

In other words, the main examples are best read as reference workflows for
the current infrastructure rather than one-command portable demos.

## What New Users Can Ignore At First

These are usually not the best first stops for onboarding:

- [legacy_code](/Users/sli767/Documents/Analog-Design-Automation-Framwork/legacy_code)
- [slprj](/Users/sli767/Documents/Analog-Design-Automation-Framwork/slprj)
- [mask_icons](/Users/sli767/Documents/Analog-Design-Automation-Framwork/mask_icons)
- [local_xterm](/Users/sli767/Documents/Analog-Design-Automation-Framwork/local_xterm)

The dated `testbench_*.m` scripts are also better treated as reference or
exploratory material than as the primary entry path.
