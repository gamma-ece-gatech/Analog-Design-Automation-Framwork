# `integIVoClass`

## What It Is

`integIVoClass` is the low-output-impedance cousin of `integIVzClass`.
It still integrates current into voltage, but it puts more effort into driving the output node.

## Signal Picture

```mermaid
flowchart LR
    A["Current Input"] --> B["integIVoClass"]
    B --> C["Integrated Voltage Output"]
```

## When To Use It

- You want a current-input integrator that drives a tougher output environment.
- The simple high-impedance version is not a good conceptual fit.

## Constructor

```matlab
integ = integIVoClass(name, K, Av_min, GBW_min, Cs, expected_CL, differential, mymodel);
```

## Typical Example

```matlab
integ = integIVoClass("integ", -1e6, 100, 10e6, 100e-15, 2e-12, 1, mymodel);
```

## Transfer Function

Constructor-level model:

```text
H(s) = K / (s * (1 + s/omega_fnd))
omega_fnd = (1 + |A0|) / (Rs * Cs)
```

Compared with `integIVzClass`, this version starts with the non-dominant
pole already included in the constructor model.

## Good Match

- Current-to-voltage integrators with more explicit output-drive needs

## See It In A Sample Flow

- No current top-level sample script uses `integIVoClass`.
- Closest working example: [testbench_04_05_2026_CTMOD2_v2.m](../../legacy_code/testbenches/testbench_04_05_2026_CTMOD2_v2.m)

## Watch Out For

- This class is less central to the current example flows than `integIVzClass`.
- There is no direct netlisting dispatch for it today.
