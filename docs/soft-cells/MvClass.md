# `MvClass`

## What It Is

`MvClass` is a differential-to-single-ended voltage mixer with gain.
It combines subtraction and amplification in one soft cell.

## Signal Picture

```mermaid
flowchart LR
    A["Positive Input"] --> C["MvClass"]
    B["Negative Input"] --> C
    C --> D["Single-Ended Voltage Output"]
```

## When To Use It

- You want differential subtraction plus active gain.
- You want a more specialized differential-to-single-ended stage than a plain comparator.

## Constructor

```matlab
mv = MvClass(name, Av_min, GBW_min, fnd_min, expected_CL, mymodel);
```

## Typical Example

```matlab
mv = MvClass("mv1", 20, 10e6, 30e6, 2e-12, mymodel);
```

## Transfer Function

`MvClass` has asymmetric differential input paths.

Positive-side arm:

```text
H1(s) = A0 * (1 + s/omega_zmx) / ((1 + s/omega_fs) * (1 + s/omega_pm))
```

Negative-side arm:

```text
H2(s) = -A0 / (1 + s/omega_fs)
```

If output loading creates another pole, both arms are multiplied by:

```text
1 / (1 + s/omega_out)
```

## Good Match

- Differential signal-path cleanup
- Specialized gain-and-mix stages

## See It In A Sample Flow

- No current top-level sample script uses `MvClass`.
- Closest working example: [testbench_08_28_2025_LDO_model_CURRENT.m](../../legacy_code/testbenches/testbench_08_28_2025_LDO_model_CURRENT.m)

## Watch Out For

- This is a more specialized block than the core amplifier classes.
