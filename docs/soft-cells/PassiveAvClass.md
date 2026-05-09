# `PassiveAvClass`

## What It Is

`PassiveAvClass` models passive voltage scaling, usually as a resistor or capacitor divider.
It is the right block when you want attenuation or passive shaping without active gain.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["PassiveAvClass"]
    B --> C["Scaled Voltage Output"]
```

## When To Use It

- You want a passive divider.
- You want attenuation without active bias current, when possible.

## Constructor

```matlab
Avp = PassiveAvClass(name, Av_min, vocm, iQ, GBW, C_ideal, expected_CL, differential, mymodel);
```

## Typical Example

```matlab
Avp = PassiveAvClass("Avp", 0.5, 0.9, 0, NaN, 1e-12, 10e-12, 1, mymodel);
```

## Good Match

- Passive attenuation
- Capacitive divider experiments
- Simple front-end scaling

## See It In A Sample Flow

- No current top-level sample script uses `PassiveAvClass`.
- Closest working example: [testbench_08_28_2025_LDO_model_CURRENT.m](../../legacy_code/testbenches/testbench_08_28_2025_LDO_model_CURRENT.m)

## Watch Out For

- This is not a general active amplifier.
- If you need gain beyond passive division, use `ActiveAvClass`.
