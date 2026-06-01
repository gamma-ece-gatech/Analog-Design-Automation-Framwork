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

## API Functions

Common functions you are likely to call after construction:

```matlab
out_sink.set_VICM(vicm)
out_sink.load_Rin(extra_rin)
out_sink.load_Cin(extra_cin)
out_sink.modify_Rin(new_rin)
out_sink.modify_Cin(new_cin)
rin = out_sink.get_Rin();
cin = out_sink.get_Cin();
```

What they are for:

- `set_VICM(...)`: set the input common-mode assumption seen at the sink.
- `load_Rin(...)` and `load_Cin(...)`: append additional loading contributions.
- `modify_Rin(...)` and `modify_Cin(...)`: replace the sink loading assumptions directly.
- `get_Rin()` and `get_Cin()`: inspect the effective loading the sink presents.

## Transfer Function

For AC transfer-function assembly, `IVSink` is modeled as:

```text
H(s) = 1
```

Its real mathematical effect comes from loading:

- `Rload` contributes output-side resistive loading to the driving cell
- `Cload` contributes output-side capacitive loading to the driving cell

So the sink is unity as a transfer block, but it changes the upstream
cell's transfer function through loading.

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
