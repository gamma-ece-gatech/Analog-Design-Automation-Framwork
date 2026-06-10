# GAMMA-Flow

`GAMMA-Flow` is the dedicated name for this analog design automation framework.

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

1. [Architecture Overview](docs/architecture.md)
2. [Soft-Cell Catalog](docs/soft-cells.md)
3. [Soft-Cell Transfer-Function Math Reference](docs/soft-cell-transfer-functions.md)
4. [Entry Points Guide](docs/entry-points.md)
5. [Workflow Guides](docs/workflows/README.md)
6. [Environment Configuration](docs/environment.md)
7. [Development Log](docs/development-log.md)
8. [Two-Stage Amplifier Sample Script](Amplifier_two_stage_sample_script.m)
9. [Switched-Capacitor Samples](examples/switched-capacitor/README.md)

## Main Documentation

- [docs/architecture.md](docs/architecture.md):
  high-level framework structure and main layers
- [docs/soft-cells.md](docs/soft-cells.md):
  current soft-cell catalog and usage guidance
- [docs/soft-cell-transfer-functions.md](docs/soft-cell-transfer-functions.md):
  math-first reference for how each soft cell's behavioral transfer
  function is defined
- [docs/entry-points.md](docs/entry-points.md):
  where to start by goal
- [docs/workflows/README.md](docs/workflows/README.md):
  workflow index and designer-centered process docs
- [docs/environment.md](docs/environment.md):
  committed defaults and local override points for machine-specific setup
- [docs/development-log.md](docs/development-log.md):
  major milestones in the local repository history

## Main Example Entry Points

- [Amplifier_two_stage_sample_script.m](Amplifier_two_stage_sample_script.m):
  primary active example for behavioral assembly, netlisting, and
  back-annotation
- [Analog_filter_sample_script.m](Analog_filter_sample_script.m):
  active filter example with multiple topologies
- [CTMOD1_sample_script.m](CTMOD1_sample_script.m):
  continuous-time delta-sigma example

Additional switched-capacitor and quantizer sample artifacts now live
under [examples/switched-capacitor](examples/switched-capacitor) so the
repository root stays focused on the most active top-level flows.

## Repository Structure

- [analog_auto_functions](analog_auto_functions):
  main implementation code
- [analog_auto_functions/class_constructors](analog_auto_functions/class_constructors):
  soft-cell definitions
- [analog_auto_functions/soft_cell_routers](analog_auto_functions/soft_cell_routers):
  system assembly and routing
- [analog_auto_functions/gmID_sizing_scripts](analog_auto_functions/gmID_sizing_scripts):
  sizing and topology evaluation helpers
- [analog_auto_functions/netlist_automation](analog_auto_functions/netlist_automation):
  netlisting, simulation-script generation, and post-extraction helpers
- [analog_soft_cell_library](analog_soft_cell_library):
  Simulink soft-cell library
- [gmID_automation](gmID_automation):
  characterization data and related automation support
- [examples](examples):
  supporting experiments, testbenches, and sketch models that do not need
  to live at the repository root
- [docs](docs):
  documentation
- [models](models):
  generated Simulink models written by the example scripts at run time;
  contents are git-ignored (see [models/README.md](models/README.md))

Generated artifacts are kept out of version control: `slprj/` (Simulink
build cache), `dump/` (scratch run outputs), `*.slxc`, and `models/` model
files are all git-ignored.

## Current Workflow Model

The active documentation now describes the framework in three major stages:

1. build the behavioral model
2. create circuit-level artifacts
3. back-annotate and refine

The most concrete worked examples are the OTA flows documented in:

- [docs/workflows/framework-workflow.md](docs/workflows/framework-workflow.md)
- [docs/workflows/two-stage-amplifier.md](docs/workflows/two-stage-amplifier.md)
- [docs/workflows/miller-ota-family.md](docs/workflows/miller-ota-family.md)

There is also an optional sketch-first onboarding path documented in:

- [docs/workflows/sketch-first-mode.md](docs/workflows/sketch-first-mode.md)

That path starts from a Simulink sketch, imports it into a design spec,
derives routing and `connect_route(...)` scaffolds, and writes a MATLAB
script the user can run directly. The generated script can also optionally
push resolved supported values back into the original sketch model.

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

- [legacy_code](legacy_code)
- [slprj](slprj)
- [mask_icons](mask_icons)
- [local_xterm](local_xterm)

The dated scripts under [examples/testbenches](examples/testbenches) and
the supporting experiments under [examples/experiments](examples/experiments)
are also better treated as reference material than as the primary entry
path.
