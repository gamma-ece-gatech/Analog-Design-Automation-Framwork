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

## API Functions

Common functions you are likely to call after construction:

```matlab
comp.set_timing()
comp.set_VICM(vicm, input_index)
comp.set_VOCM(vocm)
comp.set_fs(fs_hz)
comp.set_fout(fout_hz)
comp.modify_Rout(new_rout)
comp.modify_Cout(new_cout)
comp.modify_Cs(new_cs)
```

What they are for:

- `set_timing()`: recompute the propagation delay from the current slew-rate and pole assumptions.
- `set_VICM(..., input_index)` and `set_VOCM(...)`: update common-mode assumptions at the comparator input and output.
- `set_fs(...)` and `set_fout(...)`: provide frequency assumptions used by the comparator timing estimate.
- `modify_Rout(...)`, `modify_Cout(...)`, and `modify_Cs(...)`: update the output loading or internal shaping assumptions that affect delay.

Measured-value back-annotation helpers are also available:

```matlab
comp.backannotate_Rs(measured_rs)
comp.backannotate_Cs(measured_cs)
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
