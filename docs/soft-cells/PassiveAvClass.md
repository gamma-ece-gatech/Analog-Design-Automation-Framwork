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

## Transfer Function

The initial form depends on the selected passive topology.

Plain divider:

```text
H(s) = A0
```

Resistive divider with feed-forward zero:

```text
H(s) = A0 * (1 + s/omega_zc)
omega_zc = 2*pi*zc
```

Capacitive-divider cases can later gain a load-dependent output pole and
effective coupling zero, so the loaded form is approximately:

```text
H(s) ~ A0 * (1 + s/omega_zc) / (1 + s/omega_out)
```

## Good Match

- Passive attenuation
- Capacitive divider experiments
- Simple front-end scaling

## Topology Options

`PassiveAvClass` currently selects from these passive topologies:

- `resistive divider`
- `resistive divider with Cs`
- `capacitive divider`

Selection rule:

- If `iQ > 0`, it uses a resistive divider.
- If `iQ > 0` and `GBW` is finite and positive, it first tries the `resistive divider with Cs` option.
- If `iQ == 0`, it uses a capacitive divider.

## See It In A Sample Flow

- No current top-level sample script uses `PassiveAvClass`.
- Closest working example: [testbench_08_28_2025_LDO_model_CURRENT.m](../../legacy_code/testbenches/testbench_08_28_2025_LDO_model_CURRENT.m)

## Watch Out For

- This is not a general active amplifier.
- If you need gain beyond passive division, use `ActiveAvClass`.
