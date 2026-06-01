# `TrackSourceLinkClass`

## What It Is

`TrackSourceLinkClass` is the event-driven source-to-capacitor acquisition
link for the option-2 switched-capacitor structure.

It does not own sampled state.

## Signal Picture

```mermaid
flowchart LR
    A["Input voltage"] --> C["TrackSourceLinkClass"]
    B["Previous cap state"] --> C
    D["ClockPhaseClass"] --> C
    C --> E["End-of-track candidate voltage"]
```

## When To Use It

- A capacitor should sample a source during a clock phase.
- You want finite acquisition behavior from `Ron`, `Rsrc`, and `C`.

## Constructor

```matlab
track1 = TrackSourceLinkClass("track1", phi1, Ron, Rsrc, mymodel, "event");
```

## Typical Example

```matlab
track1 = TrackSourceLinkClass("track1", phi1, 500, 0, mymodel, "event");
track1.configure_from_cap(cap1);
```

## Behavioral Idea

It predicts:

```text
tau = (Ron + Rsrc) * C
alpha = exp(-Ttrack / tau)
Vend = Vin + alpha * (Vstart - Vin)
```

## Good Match

- Track-and-sample front ends
- Simultaneous sampling on multiple capacitors

## See It In A Sample Flow

- [SC_two_th_option2_sample_script.m](../../examples/switched-capacitor/SC_two_th_option2_sample_script.m)
- [SC_phi1_dual_sample_phi2_share_sample_script.m](../../examples/switched-capacitor/SC_phi1_dual_sample_phi2_share_sample_script.m)

## Watch Out For

- This is currently event-mode only.
- The output is a phase-end candidate value, not the continuously evolving top-plate waveform.
