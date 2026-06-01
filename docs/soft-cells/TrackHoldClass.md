# `TrackHoldClass` (Deprecated)

## What It Is

`TrackHoldClass` is a deprecated behavioral nonideal track-and-hold abstraction.

It is the earlier combined switched-capacitor block that packages:

- capacitor storage
- source acquisition
- clock phase timing
- event-mode or waveform-mode behavior

## Signal Picture

```mermaid
flowchart LR
    A["Input Voltage"] --> B["TrackHoldClass"]
    C["ClockPhaseClass"] --> B
    B --> D["Held / tracked voltage"]
```

## Current Status

This class is retained only for compatibility with older experiments.

New switched-capacitor work should use:

- `SampleCapClass`
- `TrackSourceLinkClass`
- `SwitchedCapLinkClass`

## Constructor

```matlab
th1 = TrackHoldClass("th1", phi1, Chold, Ron, Rsrc, VOCM, mymodel, "event");
```

## Typical Example

```matlab
phi1 = ClockPhaseClass("phi1", 10e6, 0.45, 0.00, 0.05);
th1 = TrackHoldClass("th1", phi1, 2e-12, 20e3, 10e3, 0.3, "", "event");
```

## API Functions

Common functions you are likely to call after construction:

```matlab
th1.set_clock_phase(phi1)
th1.set_Chold(new_chold)
th1.set_Ron(new_ron)
th1.set_Rsrc(new_rsrc)
th1.set_VOCM(new_vocm)
th1.set_held_IC(new_ic)

Ts = th1.get_sample_time();
ttrack = th1.get_track_time();
thold = th1.get_hold_time();
tau = th1.get_acquisition_tau();
alpha = th1.get_track_settling_alpha();
Vnext = th1.predict_end_of_track_value(Vstart, Vin_end);
timing = th1.export_clock_timing();
```

If you are still using the deprecated combined block for charge sharing:

```matlab
[V1_next, V2_next, alpha_share, Vavg] = th1.predict_charge_share(V1_start, th2, V2_start, Ron_share, share_time);
```

## Modes

### Event Mode

Updates only the final sampled value at the end of track.

Useful when:

- you want a compact sampled-data model
- you do not need the full within-phase waveform

### Waveform Mode

Represents more explicit within-phase evolution.

Useful when:

- you want to inspect track-time waveform behavior directly

## Key Parameters

- `Chold`
- `Ron`
- `Rsrc`
- `clock_phase`
- `simulation_mode`

## Good Match

- Single block T/H exploration
- Early nonideal sampling studies

## See It In A Sample Flow

- [SC_track_hold_sample_script.m](../../examples/switched-capacitor/SC_track_hold_sample_script.m)

## Watch Out For

- This class is deprecated for new work.
- The newer option-2 composition is the active documented SC path.
