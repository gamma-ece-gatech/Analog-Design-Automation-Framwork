# `SampleCapClass`

## What It Is

`SampleCapClass` is the core sampled-capacitor state holder in the current
option-2 switched-capacitor architecture.

It owns one capacitor voltage state and latches a new state when a phase
completes.

## Signal Picture

```mermaid
flowchart LR
    A["Track candidate"] --> C["SampleCapClass"]
    B["Share candidate"] --> C
    D["Phase gates"] --> C
    C --> E["Sampled capacitor voltage"]
```

## When To Use It

- You are building multi-capacitor switched-capacitor structures.
- You want one block to be the explicit owner of capacitor state.

## Constructor

```matlab
cap1 = SampleCapClass("cap1", C1, Vinit, mymodel);
```

## Typical Example

```matlab
cap1 = SampleCapClass("cap1", 2e-12, 0.3, mymodel);
cap2 = SampleCapClass("cap2", 1e-12, 0.0, mymodel);
```

## API Functions

The public API is intentionally small:

```matlab
cap1.set_Csample(new_capacitance)
cap1.set_initial_voltage(new_initial_voltage)
```

What they are for:

- `set_Csample(...)`: change the owned sampling capacitance and update the block mask value.
- `set_initial_voltage(...)`: change the initialized capacitor state used when the simulation starts.

In practice, `SampleCapClass` is usually used together with link blocks that consume its capacitance:

```matlab
track1.configure_from_cap(cap1)
link12.configure_from_cells(cap1, cap2)
```

## What It Does

- stores one sampled capacitor voltage
- accepts candidate next values from other SC blocks
- latches the selected next value at the end of the enabled phase

## Good Match

- Sample/sample/share topologies
- Back-to-back sampling structures
- Future SC amplifier state ownership

## See It In A Sample Flow

- [SC_two_th_option2_sample_script.m](../../examples/switched-capacitor/SC_two_th_option2_sample_script.m)
- [SC_phi1_dual_sample_phi2_share_sample_script.m](../../examples/switched-capacitor/SC_phi1_dual_sample_phi2_share_sample_script.m)

## Watch Out For

- `SampleCapClass` does not compute acquisition or sharing behavior by itself.
- It is meant to be paired with `TrackSourceLinkClass` and `SwitchedCapLinkClass`.
