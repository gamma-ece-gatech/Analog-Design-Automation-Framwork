# `GpClass`

## What It Is

`GpClass` is the current-output member of the pass-element family.
You can think of it as a tunable conductance cell.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input 1"] --> C["GpClass"]
    B["Voltage Input 2"] --> C
    C --> D["Current Output"]
```

## When To Use It

- You want pass-device-based conductance behavior at the output.
- You want a current-output specialty block.

## Constructor

```matlab
gp = GpClass(name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
```

## Typical Example

```matlab
gp = GpClass("gp1", 0.2, 10e-6, 20e-6, 50e3, 1e-3, 0.6, mymodel);
```

## Transfer Function

For the current-output form:

```text
H1(s) = Ai1 * (1 + s/omega_zby),   Ai1 = -Gpo
H2(s) = Ai2,                        Ai2 = (1 + Gpo*Rpo) / Rpo
```

If output loading creates a pole, both arms are multiplied by:

```text
1 / (1 + s/omega_BW)
```

## Good Match

- Specialty conductance elements
- Exploratory analog abstractions

## See It In A Sample Flow

- No current top-level sample script uses `GpClass`.
- Closest working example: [testbench_08_28_2025_LDO_model_CURRENT.m](../../legacy_code/testbenches/testbench_08_28_2025_LDO_model_CURRENT.m)

## Watch Out For

- This is a niche block compared with the main amplifier and filter cells.
