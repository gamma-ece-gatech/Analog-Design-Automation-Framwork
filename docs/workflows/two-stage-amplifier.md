# Two-Stage Amplifier Workflow

This guide uses
[Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m)
as a worked example of the designer-centered workflow described in
[framework-workflow.md](/Users/sli767/Documents/Analog-Design-Automation-Framwork/docs/workflows/framework-workflow.md).

The point of this page is not to say that every user must drive the flow
through one script. The point is to show how the current two-stage OTA
example maps onto the three major design stages:

1. behavioral model creation
2. circuit creation
3. back-annotation and refinement

## Before You Use This Example

This example is currently best treated as a reference flow rather than a
portable turnkey demo.

The present sample script assumes:

- MATLAB is available
- Simulink is available
- the repository path is hardcoded and must be edited locally
- the dump/output directory is hardcoded and must be edited locally
- a Cadence Spectre environment exists on a remote Linux server
- password-less SSH and SCP are available
- the remote host name and destination path are already known

Important explicit assumptions in the script:

- it changes directory with a hardcoded Windows path near the top
- it writes generated files to a hardcoded `dump` directory
- it uploads files using `ssh_upload(..., "gamma2", "~/analog_automation/netlist")`
- it pauses at a manual breakpoint before result download

## Worked Example Overview

```mermaid
flowchart TD
    A["Explore library and choose blocks"] --> B["Stage 1
    Build behavioral model"]
    B --> C["Breakpoint 1
    AC model validated"]
    C --> D["Stage 2
    Generate netlists and scripts"]
    D --> E["Breakpoint 2
    Run directory ready"]
    E --> F["Stage 3
    Post-extract and back-annotate"]
    F --> G["Refined model comparison"]
```

## Preparation: Choose The Soft Cells

For this example, the designer can determine the needed blocks by following
the signal path and load conditions.

Desired signal path:

- a voltage stimulus enters the amplifier
- the first stage converts voltage to current
- the second stage converts current back to voltage
- the output must drive a capacitive load

That leads naturally to the following choices:

- `SineSource` for input stimulus
- `IVSink` for input observation
- `GmClass` for the first stage
- `integIVzClass` for the second stage
- `IVSink` for output observation and output load

Why `integIVzClass` in this example:

- it accepts a current-type input and produces a voltage output
- it fits a second-stage role that mainly needs to drive `CL`
- the sample script explicitly avoids `integIVoClass` because extra
  low-output-impedance effort is not needed for this load condition

This is the first useful lesson from the example: block selection is based
on signal conversion and intended loading, not on a script template.

## Stage 1: Build The Behavioral Model

In this example, Stage 1 starts once the block set is chosen.

### Stage goal

Build and validate a behavioral two-stage OTA model before generating any
circuit-level implementation artifacts.

### What the designer inputs at this stage

At the system level:

- input amplitude
- input frequency
- input common-mode voltage
- output load `CL`
- desired total gain
- desired `GBW`
- desired Miller capacitance `Cc`

At the block level, the script derives:

- `Gm_min`
- `Av1_min`
- `K`
- `Av2_min`
- `fnd_min`

That ordering matters. The system is chosen first, then the block
constraints are assigned to make that system realizable.

### What the example does

The script:

- creates a Simulink model workspace
- instantiates `SineSource`, two `IVSink` objects, `GmClass`, and `integIVzClass`
- uses `integ1.Cout` as the expected load for `Gm1`
- routes the blocks with `series_route`
- completes the system response with `connect_route`
- evaluates AC behavior from the assembled transfer function `H`

Key implementation files used in this stage:

- [GmClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/GmClass.m)
- [integIVzClass.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/class_constructors/integIVzClass.m)
- [series_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/series_route.m)
- [connect_route.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/soft_cell_routers/connect_route.m)

### Stage 1 inputs and outputs

Inputs:

- chosen soft cells
- connection intent
- amplifier-level design targets
- block-level constraints derived from those targets

Outputs:

- instantiated soft-cell objects
- routed system model
- system transfer function `H`
- predicted AC metrics such as bandwidth, gain crossover frequency, and DC gain
- optional Simulink model for transient work

### Breakpoint 1 in this example

Breakpoint 1 is reached when the behavioral model has been assembled and the
predicted AC response is acceptable enough to justify circuit generation.

In this particular sample flow:

- AC validation is active
- transient simulation exists as commented reference code

So the current practical breakpoint is:

- the routed model exists
- `H` has been evaluated
- the predicted AC metrics look acceptable

## Stage 2: Create Circuit-Level Artifacts

Once Breakpoint 1 is passed, the example moves into circuit creation.

### Stage goal

Generate the Spectre, OCEAN, and batch-execution artifacts required to run
the OTA implementation in the circuit simulator flow.

### What the example does

The script:

- clears previous generated files from the dump directory
- creates a top-level Spectre netlist
- generates netlists for the source, first stage, second stage, and output sink
- generates a CMFB netlist
- generates OCEAN scripts for operating points, capacitances, pole-zero data, gains, and transient waveforms
- generates a tcsh shell script that runs all jobs
- uploads the generated artifacts to the remote Linux server

Key implementation files used in this stage:

- [netlist_top_level_gen.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/netlisting_scripts/netlist_top_level_gen.m)
- [generate_shellscript.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/generate_shellscript.m)
- [ssh_upload.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/ssh_upload.m)

### Stage 2 inputs and outputs

Inputs:

- validated soft-cell objects from Stage 1
- embedded topology and sizing decisions already made by the constructors
- destination dump directory
- remote execution location

Outputs:

- top-level Spectre netlist
- soft-cell subcircuit netlists
- CMFB support netlist
- OCEAN extraction scripts
- tcsh batch script
- a local generated-file directory and a remote uploaded run set

### Breakpoint 2 in this example

Breakpoint 2 is reached when the circuit-level artifacts are ready and the
simulation handoff is complete.

In this sample flow, that means:

- all netlists and OCEAN scripts have been generated
- the shell script has been generated
- files have been uploaded to the server
- the user is ready to run the remote Spectre jobs

The script’s manual breakpoint marker is a good representation of this
stage boundary.

## Stage 3: Back-Annotate And Refine

After the remote simulation completes and extracted results are available
locally, the example enters the refinement stage.

### Stage goal

Use circuit-extracted data to update the original soft-cell model and
compare the refined prediction against the initial behavioral estimate.

### What the example does

The script:

- downloads extracted `.txt` files from the remote server
- parses operating-point, capacitance, pole-zero, gain, and transient data
- computes refined quantities such as stage output resistance
- back-annotates `gm`, `Rout`, `Cin`, and `Cout` into `Gm1` and `integ1`
- rebuilds the system response with `connect_route`
- compares the original and back-annotated responses

Key implementation files used in this stage:

- [post_extract_oppoint.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/post_extract_scripts/post_extract_oppoint.m)
- the other helpers under
  [post_extract_scripts](/Users/sli767/Documents/Analog-Design-Automation-Framwork/analog_auto_functions/netlist_automation/post_extract_scripts)

### Stage 3 inputs and outputs

Inputs:

- extracted text result files from the simulator flow
- the original soft-cell objects built in Stage 1

Outputs:

- updated `Gm1` and `integ1` objects
- refined routed transfer function `Hnew`
- comparison between original and back-annotated model behavior

### What this stage proves

This is where the framework becomes more than a front-end netlist
generator. The original behavioral model is recalibrated using measured
circuit data.

That is the most important conceptual output of the whole workflow:

- the designer starts from an architecture-level idea
- the framework creates a circuit implementation path
- the extracted circuit behavior returns to improve the original model

## Stage Handoff Summary For This Example

### Exact Handoff Artifact Types

| Handoff | Exact artifact type | Current example |
| --- | --- | --- |
| Preparation -> Stage 1 | `.md`, `.m` | docs plus [Amplifier_two_stage_sample_script.m](/Users/sli767/Documents/Analog-Design-Automation-Framwork/Amplifier_two_stage_sample_script.m) |
| Stage 1 -> Stage 2 | `.m` plus in-memory MATLAB objects | `SineSource`, `Gm1`, `integ1`, sinks, routed model, transfer function `H` |
| Optional Stage 1 side artifact | unsaved or optionally savable Simulink model | `OTA_sample_design` created with `new_system(...)` |
| Stage 2 -> remote simulation | `.scs`, `.ocn`, `.tcsh` | generated netlists, extraction scripts, and shell script in the dump directory |
| Remote simulation -> Stage 3 | `.txt` | downloaded extracted measurement files |
| Stage 3 -> next iteration | updated in-memory MATLAB objects | back-annotated `Gm1`, `integ1`, and refined `Hnew` |

This table is intentionally direct about one important fact: the current
example does not yet serialize the Stage 1 model into a clean dedicated
handoff file. That handoff is still mostly the live MATLAB object state.

### Preparation to Stage 1

Inputs:

- soft-cell catalog
- intended two-stage OTA signal path

Outputs:

- chosen block set:
  `SineSource -> GmClass -> integIVzClass -> IVSink`

### Stage 1 to Stage 2

Inputs:

- routed behavioral model
- acceptable AC prediction

Outputs:

- configured soft-cell objects ready for netlisting

### Stage 2 to Stage 3

Inputs:

- generated netlists and scripts
- completed remote simulation run

Outputs:

- extracted `.txt` result files

### Stage 3 back to another Stage 1 iteration

Inputs:

- back-annotated block parameters

Outputs:

- refined system model for another evaluation cycle

## Exact File Types Generated In Stages 2 And 3

For this particular example, the concrete generated file types are:

- `.scs` for the top-level netlist, soft-cell subcircuits, and CMFB netlist
- `.ocn` for OCEAN extraction scripts
- `.tcsh` for the batch run script
- `.txt` for downloaded extracted results

Representative examples from the current code:

- `top_level_netlist.scs`
- `<soft_cell>_netlist.scs`
- `CMFB_netlist_<name>.scs`
- `<name>.tcsh`
- `oppoint_*_result.txt`
- `caps_*_result.txt`
- `gain_*_mag.txt`
- `gain_*_phase.txt`
- `tran_*_*.txt`

## Why This Example Still Matters

Even though the sample flow is script-driven and environment-dependent, it
is still valuable because it shows the active contract between stages:

- how blocks are chosen
- how routing and constraints produce a behavioral model
- what files are expected for circuit creation
- what files come back for refinement

That makes it a useful worked example without implying that every user must
organize their work in exactly the same script.
