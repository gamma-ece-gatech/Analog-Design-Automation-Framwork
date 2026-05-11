# Architecture Overview

This project is an analog design automation framework built around a **soft-cell abstraction**.
The core idea is that a design is first assembled from reusable behavioral building blocks, then translated into transistor-level netlists and simulation scripts, and finally refined through back-annotation from circuit simulation results.

The two-stage amplifier example in [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m) is a good entry point because it exercises the main layers of the framework end to end.

For a beginner-friendly catalog of the current soft cells, see [soft-cells.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/soft-cells.md).
For a practical map of where to start by goal, see [entry-points.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/entry-points.md).
For workflow-oriented onboarding, start with [workflows/README.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/README.md), then see [framework-workflow.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/framework-workflow.md) and the concrete [two-stage-amplifier.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/two-stage-amplifier.md) guide.
For machine-specific setup, see [environment.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/environment.md).

## One-Page Flow

```mermaid
flowchart TD
    A["User / Designer Specs
    GBW, Cc, CL, gain, stimulus"] --> B["Top-Level MATLAB Script
    Amplifier_two_stage_sample_script.m"]

    B --> C["Soft-Cell Instantiation
    SineSource
    GmClass
    integIVzClass
    IVSink"]

    C --> D["Sizing / Topology Selection
    gmID_sizing_scripts
    evaluate_Gm_5T_OTA
    evaluate_Gm_telescopic_OTA
    evaluate_integIV_*"]

    D --> E["Soft-Cell Objects
    tf models
    Rin/Rout/Cin/Cout
    VICM/VOCM
    topology chart metadata"]

    E --> F["Simulink Realization
    analog_soft_cell_library blocks
    one block per soft cell"]

    E --> G["Routing Layer
    series_route
    connect_route"]

    F --> G

    G --> H["System-Level Prediction
    MATLAB connect()
    bodeplot
    bandwidth
    dcgain
    transient simulation"]

    E --> I["Netlist Generation
    netlist_top_level_gen
    netlist_soft_cell_gen"]

    I --> J["Cell-Specific Netlisters
    netlist_Gm_cell
    netlist_integIVz_cell
    CMFB generator"]

    J --> K["Spectre Top-Level + Subckts
    .scs netlists"]

    K --> L["Simulation Script Generation
    OCEAN extraction scripts
    tcsh batch runner"]

    L --> M["Remote Execution
    ssh_upload
    Spectre
    OCEAN"]

    M --> N["Extracted Results
    gm
    gain
    poles/zeros
    node caps
    transient data"]

    N --> O["Back-Annotation
    backannotate_Gm
    backannotate_Rout
    backannotate_inherent_Cin/Cout"]

    O --> E
    O --> G
    G --> P["Refined System Model
    improved H(s)
    model vs. circuit comparison"]
```

## Layer Summary

### 1. Top-Level Script

The entry script defines the design problem and drives the whole flow.
For the two-stage OTA example, [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m) sets amplifier specs, creates soft cells, routes them, predicts AC behavior, generates Spectre and OCEAN files, and back-annotates simulation results.

### 2. Soft-Cell Classes

The framework represents each analog block as a MATLAB object with both:

- a transfer-function model for fast system prediction
- a matching Simulink block for time-domain modeling

Examples used by the amplifier flow:

- [SineSource.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/SineSource.m)
- [GmClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/GmClass.m)
- [integIVzClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/integIVzClass.m)
- [IVSink.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/IVSink.m)

The common modeling behavior for single-input/single-output blocks is defined in [SISOCellClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/SISOCellClass.m).

### 3. Sizing and Topology Selection

The soft-cell constructors do not just store user specifications. They actively choose an implementation style and estimate device-level properties.

For example:

- [GmClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/GmClass.m) tries multiple OTA topologies
- [integIVzClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/integIVzClass.m) chooses between active-integrator options

These decisions are driven by gm/ID sizing routines under [analog_auto_functions/gmID_sizing_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/gmID_sizing_scripts), such as [evaluate_Gm_5T_OTA.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/gmID_sizing_scripts/evaluate_Gm_5T_OTA.m).

Those sizing functions use characterization data stored in [gmID_automation](/Users/sli767/Documents/Analog-Design-Automation-Framwork/gmID_automation).

### 4. Routing and System Assembly

Once blocks are created, they are connected by the routing layer:

- [series_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/series_route.m)
- [connect_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/connect_route.m)

This layer does more than connect signals. It also:

- checks signal-type compatibility
- propagates common-mode assumptions
- applies inter-stage loading through `Rin`, `Rout`, `Cin`, and `Cout`
- updates both the transfer-function view and the Simulink view

This is where isolated block models become a full amplifier system model.

### 5. Behavioral Prediction

After routing, the framework uses MATLAB control models and Simulink to predict behavior before transistor-level simulation.

In the two-stage example, this includes:

- Bode response
- bandwidth and gain-bandwidth estimation
- DC gain estimation
- optional transient simulation

This stage provides a fast architectural sanity check before netlisting.

### 6. Netlist Generation

The same soft-cell objects are then translated into Spectre netlists.

Key files:

- [netlist_top_level_gen.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_top_level_gen.m)
- [netlist_soft_cell_gen.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_soft_cell_gen.m)

For the amplifier example, the important cell-specific generators are:

- [netlist_Gm_cell.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_Gm_cell.m)
- [netlist_integIVz_cell.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_integIVz_cell.m)

These functions turn selected topologies into transistor-level subcircuits with device sizes, biasing, and compensation elements.

### 7. Simulation and Result Extraction

After netlisting, the framework generates OCEAN scripts and a batch shell script to run Spectre and extract metrics.

One of the main helpers is [generate_shellscript.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/generate_shellscript.m).

The broader simulation and extraction flow lives under:

- [analog_auto_functions/netlist_automation/simulation_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/simulation_scripts)
- [analog_auto_functions/netlist_automation/post_extract_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/post_extract_scripts)

The current scripts assume a remote execution flow using SSH and a Cadence environment.

### 8. Back-Annotation and Refinement

After Spectre results return, the framework updates the original soft-cell objects using extracted quantities such as:

- transconductance
- output resistance
- input and output capacitance
- gain and pole information

This back-annotation step improves the behavioral model so the next system-level prediction is closer to transistor-level reality.

## Two-Stage Amplifier Mapping

The amplifier example can be summarized as:

1. Define amplifier-level specs like `GBW`, `Cc`, `CL`, and input stimulus.
2. Build stage 1 as a `GmClass` soft cell.
3. Build stage 2 as an `integIVzClass` soft cell.
4. Route `source -> Gm -> integrator -> sink`.
5. Predict the small-signal system response with `connect_route`.
6. Netlist the selected stage topologies into Spectre subcircuits.
7. Run circuit simulation and extract measured behavior.
8. Back-annotate the soft-cell model and compare refined vs. original predictions.

## Practical Notes

The active sample scripts now use a small project config layer for the
default PDK, local paths, remote server aliases, and model-include paths.
Older exploratory scripts may still contain hardcoded assumptions.

As documentation improves, a useful next step will be separating:

- conceptual architecture
- environment setup
- runnable examples
- legacy or experimental scripts
