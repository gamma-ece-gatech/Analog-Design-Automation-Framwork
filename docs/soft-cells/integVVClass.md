# `integVVClass`

## What It Is

`integVVClass` is a voltage-input, voltage-output integrator implemented as an active RC loop.
It is one of the most important filter-building soft cells in the repository.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["integVVClass"]
    B --> C["Integrated Voltage Output"]
```

## When To Use It

- You are building a voltage-domain active filter.
- You want an op-amp-based integrator rather than a current-domain one.

## Constructor

```matlab
integ = integVVClass(name, K, C_ideal, Av_min, GBW_min, Cs, expected_CL, differential, mymodel);
```

## Typical Example

```matlab
integ = integVVClass("integ", -1/(R3r*C5r), C5r, -Av_min, GBW, Csr, CL, 1, mymodel);
```

## API Functions

Common functions you are likely to call after construction:

```matlab
integ.modify_Cs(new_cs)
integ.set_Av(new_av)
integ.set_BW(new_bw_hz)
integ.set_fnd(new_fnd_hz)
integ.ignore_fnd()
```

What they are for:

- `modify_Cs(...)`: update the compensation or shaping capacitor used by the active loop.
- `set_Av(...)`: directly replace the closed-loop low-frequency gain term.
- `set_BW(...)`: set the dominant-pole bandwidth.
- `set_fnd(...)`: set the non-dominant pole explicitly.
- `ignore_fnd()`: remove the non-dominant pole assumption from the active model.

Back-annotation helpers are available when measured internals should drive the model:

```matlab
integ.backannotate_gm_OTA(measured_gm)
integ.backannotate_Rs(measured_rs)
integ.backannotate_Cs(measured_cs)
integ.backannotate_inherent_Cout(measured_cout)
```

## Transfer Function

Constructor-level model:

```text
H(s) = A0 / ((1 + s/omega_BW) * (1 + s/omega_fnd))
omega_BW  = 1 / (R * C * (1 + A0))
omega_fnd = (1 + A0) / (Rs * Cs)
```

So this is not a pure ideal `K/s` block. It is a closed-loop active RC
integrator approximation with one dominant pole and one non-dominant pole.

## Good Match

- Rauch filter variants
- Tow-Thomas style systems
- General voltage-domain loop design

## See It In A Sample Flow

- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)

## Watch Out For

- This is not the same thing as a simple ideal `K/s` block.
- Its behavior depends on internal amplifier gain and pole placement.
