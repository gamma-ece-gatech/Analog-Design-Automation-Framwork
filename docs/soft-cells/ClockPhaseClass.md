# `ClockPhaseClass`

## What It Is

`ClockPhaseClass` is lightweight timing metadata for sampled-data and
switched-capacitor soft cells.

It does not create a Simulink block by itself.

## Signal Picture

```mermaid
flowchart LR
    A["Fs, duty, offset, nonoverlap"] --> B["ClockPhaseClass"]
    B --> C["Shared phase timing for SC blocks"]
```

## When To Use It

- You are building any clocked sampled-data cell.
- Multiple SC blocks should share the same phase definition.

## Constructor

```matlab
phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.00, 0.05);
```

## Typical Example

```matlab
phi1 = ClockPhaseClass("phi1", 10e6, 0.45, 0.00, 0.05);
phi2 = ClockPhaseClass("phi2", 10e6, 0.45, 0.50, 0.05);
```

## What It Provides

- `get_period()`
- `get_track_time()`
- `get_hold_time()`
- `export_timing()`

## API Functions

Constructor-time timing plus the common helpers:

```matlab
phi1.set_Fs(fs_hz)
phi1.set_duty_cycle(track_fraction)
phi1.set_phase_offset(phase_fraction)
phi1.set_nonoverlap(nonoverlap_fraction)

Ts = phi1.get_period();
ttrack = phi1.get_track_time();
thold = phi1.get_hold_time();
[tstart, tstop] = phi1.get_track_window();
timing = phi1.export_timing();
```

What they are for:

- the `set_...` functions update the shared phase definition after construction
- `get_period()`, `get_track_time()`, and `get_hold_time()` expose derived timing values in seconds
- `get_track_window()` returns the active sampling window for the phase
- `export_timing()` returns a timing struct that other SC blocks can consume or log

## Good Match

- Track-and-hold models
- Sample-and-share experiments
- Future OTA-based SC phase scheduling

## See It In A Sample Flow

- [SC_two_th_option2_sample_script.m](../../examples/switched-capacitor/SC_two_th_option2_sample_script.m)
- [SC_phi1_dual_sample_phi2_share_sample_script.m](../../examples/switched-capacitor/SC_phi1_dual_sample_phi2_share_sample_script.m)

## Watch Out For

- This is timing metadata, not a standalone analog block.
- `nonoverlap` is currently descriptive timing intent, not a full switch-level nonoverlap enforcement engine.
