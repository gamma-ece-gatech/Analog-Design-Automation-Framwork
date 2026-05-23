# `SpClass`

## What It Is

`SpClass` is the base PMOS pass-element style soft cell for the tunable conductance family.
It is most useful when you want a compact device-level abstraction without dropping all the way to raw transistor netlists.

## Signal Picture

```mermaid
flowchart LR
    A["Control / Bias Side"] --> C["SpClass"]
    B["Signal Side"] --> C
    C --> D["Pass-Element Response"]
```

## When To Use It

- You want a tunable PMOS conductance abstraction.
- You are working with pass-device style blocks.

## Constructor

```matlab
sp = SpClass(name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
```

## Typical Example

```matlab
sp = SpClass("sp1", 0.2, 10e-6, 20e-6, 50e3, 1e-3, 0.6, mymodel);
```

## Transfer Function

`SpClass` is a two-arm pass-element family block:

```text
y(s) = H1(s) * u1(s) + H2(s) * u2(s)
```

Its subclasses define the exact arm gains, but the common loading pattern
is a shared output pole:

```text
1 / (1 + s/omega_BW)
```

and a bypass zero on arm 1 controlled by `zby`.

## Good Match

- Specialized conductance studies
- Pass-device-based behavioral abstraction

## See It In A Sample Flow

- No current top-level sample script uses `SpClass` directly.
- Closest working example: [testbench_08_28_2025_LDO_model_CURRENT.m](../../legacy_code/testbenches/testbench_08_28_2025_LDO_model_CURRENT.m)

## Watch Out For

- Most users will find `GpClass` or `RpvClass` easier to reason about than `SpClass` directly.
