# `RCnetNSumClass`

## What It Is

`RCnetNSumClass` generalizes the RC feedback summing idea to multiple input arms.
It is the better choice when a filter topology has three or more weighted paths into one summing node.

## Signal Picture

```mermaid
flowchart LR
    A["Input Arm 1"] --> D["RCnetNSumClass"]
    B["Input Arm 2"] --> D
    C["Input Arm N"] --> D
    D --> E["Summed Output"]
```

## When To Use It

- You need three or more RC arms.
- You are building a Tow-Thomas or similar multi-arm feedback structure.

## Constructor

```matlab
sumN = RCnetNSumClass(name, op_array, R_array, C_array, output_type, differential, mymodel);
```

## Typical Example

```matlab
sum1 = RCnetNSumClass("sum1", {"+", "+", "-"}, [R1t R3t R2t], [0 C1t 0], "voltage", 1, mymodel);
```

## Good Match

- Tow-Thomas filters
- Multi-input active summing nodes

## See It In A Sample Flow

- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)

## Watch Out For

- This is still a feedback-oriented model, not an arbitrary general-purpose analog network compiler.
