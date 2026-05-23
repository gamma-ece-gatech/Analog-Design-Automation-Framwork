# `CompClass`

## What It Is

`CompClass` models a continuous-time comparator.
It accepts a differential input and produces a single-ended analog-style decision output.

## Signal Picture

```mermaid
flowchart LR
    A["Positive Input"] --> C["CompClass"]
    B["Negative Input"] --> C
    C --> D["Decision Output"]
```

## When To Use It

- You need continuous-time comparison behavior.
- You want analog comparator timing effects without a clocked reset model.

## Constructor

```matlab
comp = CompClass(name, tp_min, Av_min, max_offset, expected_CL, mymodel);
```

## Typical Example

```matlab
comp = CompClass("comp1", 2e-9, 50, 10e-3, 1e-12, mymodel);
```

## Transfer Function

`CompClass` is not best understood as one detailed linear gain formula.
Its behavioral abstraction is:

- differential input summation
- internal pole-derived timing estimates
- output decision behavior represented mainly by propagation delay

The final delay is set from the larger of:

```text
tp_SR  = (VOH - VOL) / (2 * SR)
tp_lin = 1 / (omega_fs * sqrt(fout/fs))
tpp    = max(tp_SR, tp_lin)
```

and the transfer object is updated with:

```text
IODelay = tpp
```

## Good Match

- Continuous-time comparison stages
- Analog threshold decisions in architectural studies

## See It In A Sample Flow

- No current top-level sample script uses `CompClass`.
- Closest working example: [testbench_11_13_2025_comparator.m](../../legacy_code/testbenches/testbench_11_13_2025_comparator.m)

## Watch Out For

- If the system is sampled and explicitly clocked, `ClkCompClass` is usually the better match.
