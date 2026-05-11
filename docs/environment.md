# Environment Configuration

This project now has an explicit MATLAB config layer for machine-specific
paths and remote execution settings.

## Files

- [config/project_config.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/config/project_config.m):
  committed default config for repo-level settings
- [config/project_config_local.example.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/config/project_config_local.example.m):
  template for per-user overrides
- `config/project_config_local.m`:
  optional untracked local override file

## What Belongs In Config

Use the config layer for assumptions such as:

- default active PDK for new soft-cell objects
- local dump/output directory
- optional extra MATLAB paths
- remote SSH alias
- remote netlist working directory
- PDK model-include paths for Spectre

The active scripts and top-level netlist generator now read these values
from config instead of embedding them directly.

## Recommended Setup

1. Start from the committed defaults in
   [config/project_config.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/config/project_config.m).
2. Copy
   [config/project_config_local.example.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/config/project_config_local.example.m)
   to `config/project_config_local.m`.
3. Edit only the fields that differ on your machine.

The most important selector is `cfg.default_pdk`.
That value decides which PDK new soft-cell objects use by default.

`project_config_local.m` is ignored by git so each user can keep private
paths and server aliases local.

## Environment Variable Overrides

These optional environment variables override the MATLAB config at runtime:

- `ADAF_DUMP_DIR`
- `ADAF_REMOTE_SERVER`
- `ADAF_REMOTE_NETLIST_DIR`

## PDK Selection

The active default PDK is now selected in config, not in the base class.

- `cfg.default_pdk` chooses which PDK new soft-cell objects use
- `cfg.model_includes` defines the Spectre include lines for each PDK
- [get_PDK_info.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/gmID_sizing_scripts/get_PDK_info.m)
  still defines sizing metadata for each supported PDK
- [get_models_PDK.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/get_models_PDK.m)
  still defines the transistor model names for each supported PDK

That means selecting a PDK now has three pieces:

1. set `cfg.default_pdk`
2. make sure there is a matching `cfg.model_includes` entry
3. make sure the PDK exists in `get_PDK_info.m` and `get_models_PDK.m`

## Current Coverage

The config layer is wired into the main example flows:

- [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m)
- [Analog_filter_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Analog_filter_sample_script.m)
- [CTMOD1_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/CTMOD1_sample_script.m)
- [testbench_04_06_2026_CTMOD1_netlisting.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/testbench_04_06_2026_CTMOD1_netlisting.m)

The broader codebase still contains older exploratory scripts, so expect
some legacy paths outside these active entry points.
