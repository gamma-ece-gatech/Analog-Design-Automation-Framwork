# `SineSource`

## What It Is

`SineSource` is the standard analog stimulus block for small-signal and transient experiments.
Use it when you want to inject a clean sinusoid into a soft-cell system.

## Signal Picture

```mermaid
flowchart LR
    A["SineSource"] --> B["Voltage or Current Stimulus"]
    B --> C["Next Soft Cell"]
```

## When To Use It

- You want to test gain, bandwidth, or transient response with one tone.
- You want the simplest possible source for examples and tutorials.

## Constructor

```matlab
sine1 = SineSource("sine1", Fin, 0, amplitude, VCM, "voltage", 1, mymodel);
```

Key inputs:

- `frequency`: tone frequency in Hz
- `phase`: phase in degrees
- `amplitude`: source amplitude
- `VOCM`: common-mode level
- `signal_type`: `"voltage"` or `"current"`

## Typical Example

```matlab
sine1 = SineSource("sine1", 10e3, 0, 0.9, 0.9, "voltage", 1, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
```

## API Functions

The public API is intentionally small:

```matlab
sine1.set_amplitude(new_amplitude)
```

Use `set_amplitude(...)` when you want to sweep or back-annotate the source amplitude without rebuilding the block.

## Transfer Function

For AC transfer-function assembly, `SineSource` is modeled as:

```text
H(s) = 1
```

The sinusoidal waveform itself belongs to the time-domain source model.
In the routed small-signal graph, this block is a unity injection point.

## Good Match

- OTA examples
- Active filters
- Quick sanity checks of a signal path

## See It In A Sample Flow

- [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m)
- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)
- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m)

## Watch Out For

- If the next block expects a current input, the amplitude may need scaling.
- `SineSource` is idealized. It is for architectural prediction, not source realism.
