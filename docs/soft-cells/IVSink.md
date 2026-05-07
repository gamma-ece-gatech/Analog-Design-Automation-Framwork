# `IVSink`

## What It Is

`IVSink` is both a measurement probe and a way to apply an intentional load.
That dual role makes it one of the most important utility blocks in the framework.

## Signal Picture

```mermaid
flowchart LR
    A["Upstream Soft Cell"] --> B["IVSink"]
    B --> C["Captured Waveform + Applied Load"]
```

## When To Use It

- You want to record a node in Simulink.
- You want to tell the upstream cell what load it is driving.

## Constructor

```matlab
out_sink = IVSink("out_sink", "voltage", Inf, CL, 1, mymodel);
```

## Typical Example

```matlab
out_sink = IVSink("out_sink", "voltage", Inf, 10e-12, 1, mymodel);
series_route(integ1, 1, out_sink, 1, mymodel);
```

## Good Match

- Output observation
- Load modeling
- Quick transient captures

## See It In A Sample Flow

- [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m)
- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)
- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m)

## Watch Out For

- It is not a passive observer.
- `Rload` and `Cload` change the modeled environment of the driving cell.
