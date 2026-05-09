# `RCnetSumFBClass`

## What It Is

`RCnetSumFBClass` is a two-input RC feedback summing network.
It is one of the core building blocks for active filter synthesis in this repository.

## Signal Picture

```mermaid
flowchart LR
    A["Input Arm 1"] --> C["RCnetSumFBClass"]
    B["Input Arm 2"] --> C
    C --> D["Feedback Summing Node Output"]
```

## When To Use It

- You need a two-arm feedback network around an amplifier or integrator.
- You want resistor and capacitor arms represented as one soft cell instead of discrete bookkeeping.

## Constructor

```matlab
sumfb = RCnetSumFBClass(name, op_array, R_array, C_array, RL, CL, output_type, differential, mymodel);
```

## Typical Example

```matlab
sum_outer = RCnetSumFBClass("sum_outer", {"+", "+"}, [R1r R4r], [0 0], Inf, C2r, "voltage", 1, mymodel);
```

## Good Match

- Rauch filters
- Compact two-path feedback networks

## See It In A Sample Flow

- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)

## Watch Out For

- This class is specialized for direct feedback use.
- It supports only two arms; use `RCnetNSumClass` for larger sums.
