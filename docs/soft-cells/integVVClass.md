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

## Good Match

- Rauch filter variants
- Tow-Thomas style systems
- General voltage-domain loop design

## See It In A Sample Flow

- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)

## Watch Out For

- This is not the same thing as a simple ideal `K/s` block.
- Its behavior depends on internal amplifier gain and pole placement.
