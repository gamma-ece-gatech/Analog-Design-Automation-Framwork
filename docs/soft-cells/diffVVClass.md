# `diffVVClass`

## What It Is

`diffVVClass` is the differentiator counterpart to `integVVClass`.
It produces voltage-output differentiating behavior using an active voltage-domain implementation.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["diffVVClass"]
    B --> C["Differentiated Voltage Output"]
```

## When To Use It

- You need differentiating behavior in a system-level model.
- You want that differentiator to include realistic amplifier limits.

## Constructor

```matlab
diff = diffVVClass(name, K, C_ideal, Av_min, GBW_min, Cs, CL, differential, mymodel);
```

## Typical Example

```matlab
diff = diffVVClass("diff1", 1e6, 1e-12, 50, 10e6, 100e-15, 1e-12, 1, mymodel);
```

## Good Match

- Control or filter concepts that explicitly need differentiation

## See It In A Sample Flow

- No current top-level sample script uses `diffVVClass`.
- Closest working example: [testbench_03_06_2025_differentiator.m](../../legacy_code/testbenches/testbench_03_06_2025_differentiator.m)

## Watch Out For

- Differentiators are noise-sensitive by nature.
- This is a more specialized soft cell than the main integrator family.
