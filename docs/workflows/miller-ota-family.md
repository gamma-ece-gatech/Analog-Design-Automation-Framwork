# Miller OTA Family Workflow

This guide documents
[Amplifier_miller_ota_family_sample_script.m](../../Amplifier_miller_ota_family_sample_script.m),
which is a behavioral architecture study for four OTA variants built from
the framework's current soft cells.

Use this page when you want to answer a practical question:

How do I assemble Miller-compensated and nested-Miller OTA topologies in
the current routing flow before I commit to one circuit implementation?

This guide is intentionally narrower than
[two-stage-amplifier.md](two-stage-amplifier.md):

- this page focuses on Stage 1 behavioral architecture exploration
- the older two-stage guide remains the main end-to-end example that
  continues into netlisting, remote Spectre execution, and
  back-annotation

## Scope

The sample script builds and compares these four designs:

1. `GmClass -> integIVzClass`
2. `GmClass -> RCFBShuntShuntClass -> GmClass -> TheveninClass`
3. `GmClass -> RCFBShuntShuntClass -> GmClass -> integIVzClass`
4. `GmClass -> RCFBShuntShuntClass -> GmClass -> RCFBShuntShuntClass -> GmClass -> TheveninClass`

The point is not that these are the only valid OTA abstractions.
The point is that they exercise the current library's active Miller-style
building blocks in a way that a new user can inspect and extend.

## Before You Use This Example

This sample flow assumes:

- MATLAB is available
- Simulink is available
- the project config has already been reviewed for the local machine
- you want a behavioral AC-model comparison, not a full netlisting run

Unlike [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m),
this sample does not continue into Spectre and OCEAN generation.

## Why These Four Designs

The four variants show a progression in how the same framework can model
increasingly rich compensation structure.

| Design | Signal flow idea | Main lesson |
| --- | --- | --- |
| 1 | `Gm -> integIVz` | the canonical two-stage Miller OTA path |
| 2 | `Gm -> shunt-shunt shell -> Gm -> Thevenin` | replace the active integrator second stage with an explicit feedback shell plus a second `Gm` |
| 3 | `Gm -> shunt-shunt shell -> Gm -> integIVz` | add a third stage while still keeping the final stage as the familiar current-input integrator |
| 4 | `Gm -> shunt-shunt shell -> Gm -> shunt-shunt shell -> Gm -> Thevenin` | stack two feedback shells to study a nested-Miller-style three-stage chain |

## Design Assumptions Used In This Sample

The script makes a few explicit modeling choices that are worth calling
out.

### 1. `TheveninClass` is the bridge into voltage-domain feedback shells

`GmClass` emits a current output.
`RCFBShuntShuntClass` expects a voltage input.

So whenever a `GmClass` stage must drive an `RCFBShuntShuntClass`, the
sample inserts a `TheveninClass` adapter to expose the upstream current as
a voltage-domain node with propagated output resistance.

### 2. The script uses `RCFBShuntShuntClass` as the Miller-style shell

The shell is treated as a behavioral two-input voltage summer with:

- port 1 for the forward signal
- port 2 for the feedback voltage
- output voltage that drives the next `GmClass`

### 3. The nested three-stage example uses the final output node as the
common feedback source

In Design 4, the final `gm3_bridge` output is routed back to both
`sum_fb_23` and `sum_fb_12`.

That is the behavioral choice this sample uses to represent a
nested-Miller-style structure:

- the inner shell wraps the last transconductance handoff
- the outer shell reaches back to the earlier interstage node

It is a workflow example, not a claim that every transistor-level
nested-Miller implementation must map exactly this way.

## Stage 1 Workflow In This Sample

This script is meant to show how the current Stage 1 architecture flow
works for OTA families.

```mermaid
flowchart TD
    A["Choose compensation family"] --> B["Choose soft cells by signal type"]
    B --> C["Insert adapters where current must become voltage"]
    C --> D["Route the chain with series_route(...)"]
    D --> E["Close the AC path with connect_route(...)"]
    E --> F["Compare gain, GBW, and response shape"]
```

The designer inputs are:

- target `GBW`
- output load `CL`
- outer compensation capacitor target
- inner compensation capacitor target
- per-stage gain assumptions

The script then derives:

- `Gm_outer_min`
- `Gm_inner_min`
- `K_outer`
- `K_inner`

Those become the block-level constructor inputs.

## Topology Walkthrough

### Design 1: Canonical Two-Stage Miller OTA

```mermaid
flowchart LR
    A["SineSource"] --> B["GmClass"]
    B --> C["integIVzClass"]
    C --> D["IVSink / CL"]
```

Why this is still important:

- it is the simplest current active sample flow in the repository
- it matches the older worked example closely
- it gives a baseline for gain and GBW before adding explicit feedback
  shells

### Design 2: Two-Stage OTA With Explicit RC Feedback Shell

```mermaid
flowchart LR
    A["SineSource"] --> B["Gm1"]
    B --> C["Thevenin"]
    C --> D["RCFBShuntShunt"]
    D --> E["Gm2"]
    E --> F["Thevenin"]
    F --> G["IVSink / CL"]
    F --> D
```

Why this variant exists:

- it separates the RC feedback behavior from the second-stage gain block
- it shows how to keep the feedback shell explicit rather than folded into
  an active integrator class

### Design 3: Three-Stage OTA With One Explicit Miller Shell

```mermaid
flowchart LR
    A["SineSource"] --> B["Gm1"]
    B --> C["Thevenin"]
    C --> D["RCFBShuntShunt"]
    D --> E["Gm2"]
    E --> F["integIVz"]
    F --> G["IVSink / CL"]
    F --> D
```

Why this variant exists:

- it extends the two-stage shell idea into a three-stage signal chain
- it keeps the last stage in the familiar `integIVzClass` form
- it is a convenient stepping stone before the fully nested shell example

### Design 4: Nested-Miller-Style Three-Stage Chain

```mermaid
flowchart LR
    A["SineSource"] --> B["Gm1"]
    B --> C["Thevenin"]
    C --> D["RCFBShuntShunt (outer)"]
    D --> E["Gm2"]
    E --> F["Thevenin"]
    F --> G["RCFBShuntShunt (inner)"]
    G --> H["Gm3"]
    H --> I["Thevenin"]
    I --> J["IVSink / CL"]
    I --> G
    I --> D
```

Why this variant exists:

- it demonstrates how the framework can route two explicit feedback shells
  in one signal path
- it shows why the exported-impedance and feedback-annotation helpers were
  useful additions
- it gives a current active example of overlapping feedback metadata in
  the routing layer

### Nested-Loop Tracing Note

The current loop-gain tracer can usually identify both feedback closures in
Design 4 because the inner and outer loops close around different
`SumFBClass` objects.

For this sample, that means:

- the inner loop is traced around `sum_fb_23`
- the outer loop is traced around `sum_fb_12`

The important modeling convention is that the two extracted loop gains are
not symmetric.

For the inner loop, the tracer follows the local closure:

```text
sum_fb_23 -> gm3 -> gm3_bridge -> sum_fb_23
```

So the reported inner-loop gain does not include the outer shell or the
`gm2` stage.

For the outer loop, the tracer follows the longer embedded path:

```text
sum_fb_12 -> gm2 -> gm2_bridge -> sum_fb_23 -> gm3 -> gm3_bridge -> sum_fb_12
```

So the reported outer-loop gain keeps the inner loop active in the traced
forward path rather than explicitly opening it first.

This is useful for compensation-oriented design work, but it is not a full
multiloop return-ratio extraction. In other words:

- inner-loop LG is effectively local, with the outer loop absent from the
  traced path
- outer-loop LG is evaluated with the inner loop still embedded in the
  path

## What The Script Produces

The script:

- builds one Simulink model per design
- assembles a closed-loop transfer function for each design
- evaluates DC gain and gain crossover
- exports a shared Bode comparison plot
- exports a CSV of frequency, magnitude, and phase data for all four
  designs

Output location:

- [dump/miller_ota_family_sample](../../dump/miller_ota_family_sample)

Main generated artifacts:

- [miller_ota_family_frequency_response.png](../../dump/miller_ota_family_sample/miller_ota_family_frequency_response.png)
- [miller_ota_family_frequency_response.csv](../../dump/miller_ota_family_sample/miller_ota_family_frequency_response.csv)

## Current Reference Results

From the latest documented run on `2026-05-23`:

- Design 1: DC gain `40.77 dB`, GBW `51.91 MHz`
- Design 2: DC gain `40.33 dB`, GBW `39.58 MHz`
- Design 3: DC gain `60.93 dB`, GBW `45.35 MHz`
- Design 4: DC gain `60.50 dB`, GBW `31.53 MHz`

These numbers are not a universal target.
They are a snapshot of what the current behavioral constructors and
routing rules produce for this sample's chosen `CL`, `GBW`, and
compensation-cap values.

## When To Use Which Design

- Start with Design 1 when you want the simplest two-stage current-input
  Miller OTA path.
- Use Design 2 when you want the RC feedback shell to remain explicit.
- Use Design 3 when you want a three-stage architecture but still want the
  last stage to be an active integrator.
- Use Design 4 when you want to study how the current routing flow behaves
  with two overlapping Miller-style feedback shells.

## Relationship To The Older Two-Stage Example

Use [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m)
when you want:

- the end-to-end sample that continues into netlisting
- OCEAN script generation
- remote Spectre execution
- post-extraction back-annotation

Use [Amplifier_miller_ota_family_sample_script.m](../../Amplifier_miller_ota_family_sample_script.m)
when you want:

- a topology study across multiple Miller-style OTA abstractions
- a concentrated example of current routing and feedback-shell assembly
- a behavioral comparison before choosing which architecture to refine
