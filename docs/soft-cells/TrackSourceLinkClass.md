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

## API Functions

Common functions you are likely to call after construction:

```matlab
track1.configure_from_cap(cap1)
Ts = track1.get_sample_time();
ttrack = track1.get_track_time();
timing = track1.export_clock_timing();
tau = track1.get_acquisition_tau(cap1);
alpha = track1.get_track_settling_alpha(cap1);
Vnext = track1.predict_track(cap1, Vstart, Vin_end);
```

What they are for:

- `configure_from_cap(...)`: copy the target capacitance from a `SampleCapClass` object into the link block.
- `get_sample_time()`, `get_track_time()`, and `export_clock_timing()`: expose the linked phase timing.
- `get_acquisition_tau(...)`: compute the effective acquisition time constant from `Ron`, `Rsrc`, and the target capacitor.
- `get_track_settling_alpha(...)`: return the end-of-track settling factor.
- `predict_track(...)`: predict the final sampled value without running a full waveform simulation.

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
