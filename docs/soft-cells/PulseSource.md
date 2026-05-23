# `PulseSource`

## What It Is

`PulseSource` generates a repeating pulse waveform for time-domain testing.
It is the right source when the shape and timing of edges matter more than sinusoidal AC behavior.

## Signal Picture

```mermaid
flowchart LR
    A["PulseSource"] --> B["Pulse / Clock-Like Waveform"]
    B --> C["Next Soft Cell"]
```

## When To Use It

- You want edge-driven transient behavior.
- You want to excite slewing, switching, or charge/discharge dynamics.

## Constructor

```matlab
src = PulseSource("src", frequency, delay, amplitude, duty_cycle, rise_fall_time, VOCM, "voltage", 1, mymodel);
```

## Typical Example

```matlab
clk = PulseSource("clk", 10e6, 0, 0.9, 0.5, 1e-9, 0.9, "voltage", 0, mymodel);
```

## Transfer Function

For AC transfer-function assembly, `PulseSource` is also modeled as:

```text
H(s) = 1
```

Its edge timing and waveform shape matter in Simulink transient
simulation, not in the small-signal transfer-function graph.

## Good Match

- Slewing experiments
- Comparator or switching-oriented tests
- Time-domain-only bring-up

## See It In A Sample Flow

- No current top-level sample script uses `PulseSource`.
- Closest working example: [testbench_02_12_2026_clk_comparator.m](../../legacy_code/testbenches/testbench_02_12_2026_clk_comparator.m)

## Watch Out For

- This is still a soft-cell source, so the pulse is simplified.
- Use `ImpulseSource` instead when you want an ideal impulse experiment.
