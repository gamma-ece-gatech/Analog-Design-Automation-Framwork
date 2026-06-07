# Switched-Capacitor Modeling

This page documents the current switched-capacitor modeling direction in
`GAMMA-Flow`.

It is intentionally focused on the active experimental path rather than a
finished production flow.

## What Exists Today

The current switched-capacitor support is aimed at:

- architecture exploration
- sketch-first Simulink topology capture
- compact event-driven sampled-data prediction
- simple charge sharing and finite acquisition behavior

The active classes are:

- [ClockPhaseClass](soft-cells/ClockPhaseClass.md)
- [SampleCapClass](soft-cells/SampleCapClass.md)
- [TrackSourceLinkClass](soft-cells/TrackSourceLinkClass.md)
- [SwitchedCapLinkClass](soft-cells/SwitchedCapLinkClass.md)
- [SCLVShiftClass](soft-cells/SCLVShiftClass.md)
- [SCLVShift1Class](soft-cells/SCLVShift1Class.md)
- [SCFBSumClass](soft-cells/SCFBSumClass.md)
- [SCMdacClass](soft-cells/SCMdacClass.md)
- [SCSARDACClass](soft-cells/SCSARDACClass.md)
- [SARLogicClass](soft-cells/SARLogicClass.md)
- [SCSARAdcClass](soft-cells/SCSARAdcClass.md)

For the active first-order error-feedback noise-shaping SAR example, see
[workflows/first-order-ns-sar.md](workflows/first-order-ns-sar.md).

## Current Modeling Philosophy

The switched-capacitor work now uses two different abstraction styles.

### 1. Event Mode

This is the main active abstraction.

In event mode, a block does not try to expose the full within-phase analog
waveform. Instead, it computes the settled result reached by the end of a
clock phase and updates state only at that phase boundary.

Typical event-mode operations are:

- source-to-capacitor acquisition with finite `Ron`, `Rsrc`, and `C`
- held-state propagation between phases
- capacitor-to-capacitor charge sharing using charge conservation and
  finite equalization

This is the preferred abstraction when:

- you care about sampled values more than detailed internal waveforms
- you want a concise Simulink sketch
- you are building larger switched-capacitor networks

### 2. Waveform Mode

This is a more explicit within-phase model.

It is useful when you want to inspect the actual top-plate waveform during
track or the transient equalization behavior during a sharing interval.

Today, the active documented path is centered on the option-2 primitive
split and event mode.

## Active SC Structure

### Option-2 Primitive Split

The newer direction separates storage from connection behavior:

- `SampleCapClass`: owns sampled capacitor state
- `TrackSourceLinkClass`: predicts end-of-track acquisition result
- `SwitchedCapLinkClass`: predicts end-of-share capacitor redistribution
- `SCLVShiftClass`: stores a capacitor offset in `phi1` and applies it as
  a level shift in `phi2`
- `SCLVShift1Class`: extends the level shifter with independently timed
  `Cfly` and load-cap sampling plus `Cfly`/`CL` charge sharing

This is the active preferred composition style for new switched-capacitor
experiments because it is:

- more human interpretable
- easier to sketch as a topology
- easier to extend toward SC amplifiers later

## Phase Convention

The current event-driven blocks use this convention:

- a link computes the candidate next state during its active phase
- the destination `SampleCapClass` latches that result at the end of the
  phase
- between phase edges, the sampled state holds its previous value

In other words:

- `phi = 1` means the switched connection or acquisition path is active
- a delayed/event-driven shell computes the phase-end settled result from
  the stored sample
- the visible state jump is published at the rising edge of the transfer
  phase so downstream blocks can consume it within that phase

That convention is important when comparing:

- event-driven reference plots
- Simulink event-driven block behavior
- waveform-mode traces

## Current Class Roles

### `ClockPhaseClass`

Shared timing metadata for sampled-data blocks.

It defines:

- sample rate
- duty cycle
- phase offset
- nonoverlap intent

### `SampleCapClass`

Behavioral sampled capacitor state holder.

It stores one capacitor voltage state and updates that state from
candidate phase-end values produced by other switched-cap blocks.

### `TrackSourceLinkClass`

Source-to-capacitor acquisition predictor.

It models finite acquisition using:

```text
tau = (Ron + Rsrc) * C
```

and predicts:

```text
Vend = Vin + alpha * (Vstart - Vin)
alpha = exp(-Ttrack / tau)
```

### `SwitchedCapLinkClass`

Capacitor-to-capacitor sharing predictor.

It models charge-sharing behavior using capacitor-weighted charge
conservation and a finite equalization factor over the enabled share
window.

### `SCLVShiftClass`

Capacitor level-shift predictor.

It stores the capacitor voltage in `phi1`:

```text
stored_delta = VB_set - VA_set
```

If `VA_set` is omitted, it uses the live `A` terminal value:

```text
stored_delta = VB_set - VA_phi1
```

Then in `phi2` it applies that stored offset:

```text
VB = VA_phi2 + stored_delta
```

This makes it a compact behavioral primitive for auto-zeroing, correlated
double sampling, offset/noise cancellation, and charge-pump modeling.

### `SCLVShift1Class`

Load-aware capacitor level-shift predictor.

It stores a flying-capacitor voltage in `phi1_fly`:

```text
fly_delta = VB_set - VA_set
```

During `phi1_cl`, the load capacitor samples:

```text
cl_delta = Vclb - Vcla
```

During `phi2`, the two capacitors merge by charge sharing:

```text
shared_delta = (Cfly*fly_delta + CL*cl_delta) / (Cfly + CL)
VB = VA_phi2 + shared_delta
```

This is useful when the output/load capacitance is part of the sampled
charge state rather than just a probe.

`phi2` may overlap `phi1_cl` for this model, but it must not overlap
`phi1_fly`; otherwise the flying capacitor would be sampled and shared at
the same time.

When `phi1_cl` overlaps `phi2`, the newly sampled CL state is staged for
the next `phi2` interval. The current `VB` output is held during the
overlap, so changing `Vcla` during the reserved/sample window does not
perturb the conversion residue that is being sampled.

### `TrackHoldClass`

Legacy combined track-and-hold abstraction retained only for
compatibility with older experiments.

## Current Limitations

The current switched-capacitor path does **not** yet model:

- explicit bottom-plate parasitics
- charge injection
- clock feedthrough
- `kT/C` noise
- automatic sketch importer support for the new SC primitives
- transistor-level netlisting for SC cells

It now does include compact OTA-assisted switched-cap shells for:

- sample-and-hold / SC summing / simple integrator behavior through `SCFBSumClass`
- pipelined-ADC residue amplification through `SCMdacClass`

So today this is primarily a behavioral and architectural modeling layer.

## Current Sample Flows

Useful examples in the repository:

- [SC_two_th_option2_sample_script.m](../examples/switched-capacitor/SC_two_th_option2_sample_script.m)
- [SC_phi1_dual_sample_phi2_share_sample_script.m](../examples/switched-capacitor/SC_phi1_dual_sample_phi2_share_sample_script.m)
- [SC_back_to_back_th_charge_sharing_sample_script.m](../examples/switched-capacitor/SC_back_to_back_th_charge_sharing_sample_script.m)
- [SC_lvshift_voltage_doubler_sample_script.m](../examples/switched-capacitor/SC_lvshift_voltage_doubler_sample_script.m)
- [SC_miller_ota_equivalent_experiment.m](../examples/experiments/SC_miller_ota_equivalent_experiment.m)

These are the best current references for:

- two-capacitor option-2 composition
- simultaneous sampling followed by charge sharing
- single-capacitor option-2 track-and-hold equivalent
- flying-capacitor level shifting with `SCLVShiftClass`
- validating `SCOTAEquivalent` on more complicated Miller-family OTA models

## Recommended Starting Point

If you want to build a new switched-capacitor sketch today:

1. create `ClockPhaseClass` objects first
2. build from:
   - `SampleCapClass`
   - `TrackSourceLinkClass`
   - `SwitchedCapLinkClass`
3. validate the event-driven behavior against a simple reference script
4. only expand toward waveform-level detail if the phase-end abstraction is
   not enough
