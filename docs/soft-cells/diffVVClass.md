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

## Transfer Function

Constructor-level model:

```text
H(s) = K_eff * s / ((1 + s/omega_BW) * (1 + s/omega_fnd))
```

with the realized differentiator scale and poles computed as:

```text
K_eff     = A0 * R * C / (1 + A0)
omega_BW  = (1 + A0) / (R * C)
omega_fnd = 1 / (Rs * Cs)
```

So `diffVVClass` is the differentiator counterpart of `integVVClass`,
with a zero at the origin and two finite poles.

## Good Match

- Control or filter concepts that explicitly need differentiation

## See It In A Sample Flow

- No current top-level sample script uses `diffVVClass`.
- Closest working example: [testbench_03_06_2025_differentiator.m](../../legacy_code/testbenches/testbench_03_06_2025_differentiator.m)

## Watch Out For

- Differentiators are noise-sensitive by nature.
- This is a more specialized soft cell than the main integrator family.
