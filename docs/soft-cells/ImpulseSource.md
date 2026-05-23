# `ImpulseSource`

## What It Is

`ImpulseSource` generates an ideal impulse-like excitation aligned to a sampling grid.
It is especially useful for loop-filter identification and impulse-response experiments.

## Signal Picture

```mermaid
flowchart LR
    A["ImpulseSource"] --> B["Impulse-Like Excitation"]
    B --> C["Loop Filter or System Under Test"]
```

## When To Use It

- You want an impulse response.
- You want to estimate STF or NTF behavior from a time-domain model.

## Constructor

```matlab
imp = ImpulseSource("imp", Fs, N, VOCM, "current", 1, mymodel);
```

## Typical Example

```matlab
sine1 = ImpulseSource("sine1", Fs, N, VCM, "current", 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
```

## Transfer Function

For AC transfer-function assembly, `ImpulseSource` is modeled as:

```text
H(s) = 1
```

The impulse behavior is part of the time-domain excitation model. In the
routed small-signal graph, the source is a unity entry point.

## Good Match

- Delta-sigma loop studies
- Loop-filter extraction
- Educational impulse-response demos

## See It In A Sample Flow

- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m)

## Watch Out For

- This is not a physical pulse source.
- It is mainly a system-identification tool inside the behavioral flow.
