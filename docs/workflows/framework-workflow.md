# Framework Workflow

This page describes the framework from the perspective of how a designer
naturally works through a design problem.

It is intentionally not tied to one sample script. A script is only one
possible way to carry state between stages.

For worked examples using the current OTA sample flows, see
[two-stage-amplifier.md](two-stage-amplifier.md) and
[miller-ota-family.md](miller-ota-family.md).

## Designer-Centered View

A designer usually does not begin by filling in every numeric constraint at
once. The more natural order is:

1. inspect what soft cells are available
2. choose the blocks that match the target system
3. connect those blocks into a system structure
4. assign block specs, loads, and design constraints
5. validate the behavioral model
6. generate the circuit implementation
7. back-annotate circuit results into the model

That ordering can start from either of these active entry styles:

- script-first: write the MATLAB workflow script directly
- sketch-first: draw or edit a Simulink model first, then import it into a
  MATLAB script scaffold

That sequence leads to three major working stages, plus one preparation
step.

## Workflow At A Glance

```mermaid
flowchart TD
    A["Preparation
    Explore the library"] --> B["Stage 1
    Build the behavioral model"]
    B --> C["Breakpoint 1
    Behavioral model is assembled and validated"]
    C --> D["Stage 2
    Create circuit-level artifacts"]
    D --> E["Breakpoint 2
    Netlists and simulation setup are ready"]
    E --> F["Stage 3
    Back-annotate and refine"]
    F --> G["Updated behavioral model
    ready for another iteration"]
```

## Entry Styles

The same three-stage framework can now be entered in two different ways.

```mermaid
flowchart LR
    A["Script-First Entry
    user writes MATLAB workflow script"] --> C["Stage 1
    behavioral model assembly"]
    B["Sketch-First Entry
    user draws Simulink sketch"] --> B2["import_simulink_softcell_sketch
    -> design spec
    -> generated MATLAB scaffold"] --> C
    C --> D["Stage 2
    circuit-level artifacts"]
    D --> E["Stage 3
    back-annotate and refine"]
```

## Preparation: Explore The Library

Before building anything, the designer needs to know what building blocks
are available and what signal conversions they support.

Typical designer questions:

- what soft cells already exist?
- which ones are mature enough to use?
- which blocks support behavioral modeling only, and which also support netlisting?
- which signal types do they accept and produce?

Primary reference:

- [soft-cells.md](../soft-cells.md)

Typical inputs:

- target architecture idea
- required signal path, such as `voltage -> current -> voltage`
- any initial preference about sources, loads, or special support blocks

Typical outputs:

- a shortlist of candidate soft cells
- a tentative signal-flow plan
- a decision about which cells are acceptable for the intended workflow

At the end of this step, the designer should know which blocks are even in
play.

## Stage 1: Build The Behavioral Model

This is the first major stage. Its purpose is to turn a rough architecture
idea into a runnable behavioral model.

The important shift here is:

- first choose and connect the blocks
- then assign block-level specs and constraints
- then validate the assembled model

### Stage Goal

Produce an assembled soft-cell model that can predict system behavior and be
checked before circuit generation.

### Typical designer questions

- which specific blocks should represent my system?
- how should they be connected?
- what gain, bandwidth, load, common-mode, or timing constraints should I place on each block?
- does the assembled system behave plausibly before circuit generation?

### Typical inputs

- selected soft cells from the library
- intended connection topology
- system-level targets such as gain, bandwidth, load, sampling rate, or common-mode levels
- block-level design constraints derived from those system targets
- stimulus and observation choices

### Typical actions

- instantiate source, processing, and sink soft cells
- define block-level constraints
- route blocks with the routing layer
- build the system transfer-function view
- optionally build the Simulink view for time-domain prediction
- simulate or inspect AC and transient behavior

### Typical outputs and artifacts

- instantiated soft-cell objects
- block topology and routing definition
- behavioral transfer functions and routed system response
- optional Simulink model
- predicted metrics such as gain, bandwidth, crossover frequency, pole-zero behavior, or transient response

### Breakpoint 1

This stage is complete when the behavioral model is assembled and the
designer is satisfied that the architecture is worth implementing at the
circuit level.

What should exist at this breakpoint:

- a chosen block list
- a connection graph or routing plan
- assigned block constraints
- validated behavioral predictions

Important note:

These artifacts do not have to live in one monolithic script. In the
current repository, they often live in MATLAB objects created by a script,
but the conceptual contract is broader than that.

In the newer sketch-first mode, Stage 1 can also begin as a top-level
Simulink diagram that is imported into a generated script scaffold before
the rest of the active flow continues.

The important boundary is that the imported model is a seed artifact, while
the generated `.m` script remains the main handoff into the established
behavioral, routing, and netlisting flow.

For supported blocks, the generated script can also push resolved values
back into the original sketch model after construction and routing. That
gives the sketch-first path a partial round-trip, even though the script
still remains the main editable workflow artifact.

### Sketch-First Stage 1 Subflow

For sketch-first use, the Stage 1 handoff is more explicit than the older
object-only description:

```mermaid
flowchart TD
    A["Simulink Sketch
    block placement
    hierarchy
    probes
    rough connectivity"] --> B["extract_softcell_graph
    normalized spec"]
    B --> C["generate_route_plan_from_spec
    series_route plan
    hierarchy interface plan"]
    B --> D["generate_connect_plan_from_spec
    active AC path plan"]
    C --> E["generate_m_script_from_spec"]
    D --> E
    E --> F["Generated MATLAB Script
    constructors
    route scaffold
    connect_route scaffold"]
    F --> F2["Optional push-back sync
    sync_soft_cells_to_sketch_model"]
    F2 --> A
    F --> G["User fills in unresolved specs
    and continues through the normal flow"]
```

## Stage 2: Create Circuit-Level Artifacts

This is the second major stage. It begins only after the behavioral model
looks good enough to justify transistor-level implementation.

### Stage Goal

Convert the validated soft-cell configuration into netlists, extraction
scripts, and a runnable simulation setup.

### Typical designer questions

- which netlist-supported cells correspond to the behavioral blocks I chose?
- what concrete circuit topology did each block resolve to?
- what files do I need in order to run Spectre and extract useful results?
- where should those generated files be placed and run?

### Typical inputs

- validated soft-cell objects from Stage 1
- selected topologies and sizing results embedded in those objects
- supply and process information
- simulation setup choices
- output directory or run directory

### Typical actions

- generate the top-level netlist
- generate subcircuit netlists for supported soft cells
- generate support circuitry such as CMFB where required
- generate OCEAN extraction scripts
- generate shell or batch scripts for simulation
- move or upload the generated files into the execution environment

### Typical outputs and artifacts

- top-level Spectre netlist
- subcircuit netlists
- OCEAN extraction scripts
- shell script for batch execution
- a run directory or dump directory containing generated artifacts

### Breakpoint 2

This stage is complete when the circuit-level artifacts exist and the
simulation setup is ready to run.

What should exist at this breakpoint:

- netlists ready for simulation
- extraction scripts ready for measurement
- a known run location
- a known handoff method into the simulator environment

## Stage 3: Back-Annotate And Refine

This is the third major stage. It closes the loop between behavioral
prediction and transistor-level implementation.

### Stage Goal

Use extracted circuit results to update the original soft-cell model and
compare the refined system behavior against the initial prediction.

### Typical designer questions

- what did the circuit actually achieve?
- which block parameters shifted most from the initial estimate?
- how should those measured values update the behavioral model?
- after refinement, does the system still meet the original design intent?

### Typical inputs

- extracted result files from simulation
- original soft-cell objects from Stage 1
- post-extraction helper functions

### Typical actions

- parse extracted text or measurement files
- recover quantities such as `gm`, gain, poles, zeros, and capacitances
- compute refined block parameters such as output resistance
- back-annotate those values into the soft-cell objects
- rebuild the system model and compare pre- and post-annotation behavior

### Typical outputs and artifacts

- updated soft-cell objects
- refined behavioral transfer functions
- comparison plots or metrics showing original versus back-annotated behavior
- a clearer decision about whether another design iteration is needed

## File-Based View Of Stage Handoffs

The framework is object-centric, but it is still useful to describe the
stage handoffs in artifact terms.

## Exact Artifact Types By Stage

The table below describes the current handoff artifacts as precisely as the
active implementation allows.

| Stage handoff | Exact artifact type | Examples in current flow | Current stability |
| --- | --- | --- | --- |
| Preparation -> Stage 1 | `.md`, `.m` | soft-cell docs, user workflow script | explicit but lightweight |
| Stage 1 -> Stage 2 | `.m` plus in-memory MATLAB objects | configured soft-cell instances, routed model, transfer function `H` | partially implicit |
| Optional Stage 1 side artifact | unsaved or optionally savable Simulink model | model created with `new_system(...)` | not yet a reliable handoff artifact |
| Stage 2 -> simulation environment | `.scs`, `.ocn`, `.tcsh` | top-level netlist, subcircuit netlists, OCEAN extraction scripts, batch shell script | explicit and strong |
| Simulation runtime byproducts | `.log` and simulator-generated run data | Spectre log files | environment-dependent |
| Simulation results -> Stage 3 | `.txt` | operating point, capacitance, gain, pole-zero, and transient result files | explicit and strong |
| Stage 3 -> next iteration | updated in-memory MATLAB objects, reused `.m` workflow | back-annotated soft-cell objects and rebuilt transfer function | partially implicit |

The most important current limitation is that the Stage 1 to Stage 2
handoff is not yet a clean serialized design package. It is mostly carried
by MATLAB object state in memory.

### Preparation to Stage 1

Inputs:

- soft-cell documentation
- architecture intent from the designer

Outputs:

- selected block set
- connection intent

### Stage 1 to Stage 2

Inputs:

- assembled soft-cell model
- validated behavioral response

Outputs:

- configured soft-cell objects with selected topologies and constraints
- model state ready for netlisting

### Stage 2 to Stage 3

Inputs:

- generated netlists and extraction scripts
- completed circuit simulations

Outputs:

- extracted result files, often text-based measurement outputs

### Stage 3 back to Stage 1

Inputs:

- extracted circuit metrics

Outputs:

- updated behavioral model for another evaluation cycle

## Current File-Type Notes

If you want the short practical version, the current active flow uses:

- `.m` for workflow definition and orchestration
- `.scs` for Spectre netlists
- `.ocn` for OCEAN extraction scripts
- `.tcsh` for batch execution
- `.txt` for extracted measurement results

What it does not yet reliably use is just as important:

- there is no formal saved Stage 1 design artifact such as a dedicated project file
- the behavioral-model handoff is still mostly MATLAB workspace state
- the Simulink model may exist during the session, but in the current sample flow it is not the canonical stage boundary artifact

## What To Document For Any Future Workflow

When writing a workflow guide for a specific design example, make these
items explicit:

- which soft cells are considered first
- how the designer chooses among them
- what the assembly order is
- what constraints are assigned after assembly
- what marks Breakpoint 1
- what files are generated for Stage 2
- what marks Breakpoint 2
- which extracted files feed Stage 3
- what gets back-annotated
- which parts are active, manual, fragile, generated, or legacy
