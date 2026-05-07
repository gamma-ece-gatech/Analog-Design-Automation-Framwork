# `GmClass`

## What It Is

`GmClass` is the framework’s main transconductance stage.
It converts an input voltage into an output current and is one of the core building blocks for OTA-like systems.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["GmClass"]
    B --> C["Current Output"]
```

## When To Use It

- You need a front stage for a two-stage amplifier.
- You want a voltage-to-current gain block before a current-input integrator.

## Constructor

```matlab
Gm1 = GmClass("Gm1", Gm_min, Av1_min, 0, integ1.Cout, mymodel);
```

## Typical Example

```matlab
Gm1 = GmClass("Gm1", Gm_min, Av1_min, 0, integ1.Cout, mymodel);
series_route(sine1, 1, Gm1, 1, mymodel);
series_route(Gm1, 1, integ1, 1, mymodel);
```

## Implementation Idea

```mermaid
flowchart LR
    A["Input Voltage"] --> B["Selected OTA Topology"]
    B --> C["Output Current"]
```

The constructor tries simpler candidate topologies first and only moves to a more complex one if needed.

## Good Match

- Two-stage OTA examples
- Front ends that naturally hand off current to the next block

## See It In A Sample Flow

- [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m)

## Watch Out For

- The output is current, not voltage.
- If you need a voltage-output stage, look at `ActiveAvClass` instead.
