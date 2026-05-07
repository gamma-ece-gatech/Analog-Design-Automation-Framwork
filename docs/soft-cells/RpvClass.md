# `RpvClass`

## What It Is

`RpvClass` is the voltage-output version of the pass-element family.
It behaves like a tunable impedance-divider style block.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input 1"] --> C["RpvClass"]
    B["Voltage Input 2"] --> C
    C --> D["Voltage Output"]
```

## When To Use It

- You want pass-device-based voltage division.
- You want a specialty voltage-output block that responds to loading.

## Constructor

```matlab
rpv = RpvClass(name, vdo, io_nom, io_max, Rpo_max, Gpo_min, VGS_max, mymodel);
```

## Typical Example

```matlab
rpv = RpvClass("rpv1", 0.2, 10e-6, 20e-6, 50e3, 1e-3, 0.6, mymodel);
```

## Good Match

- Tunable divider behavior
- Pass-device abstraction studies

## See It In A Sample Flow

- No current top-level sample script uses `RpvClass`.
- Closest working example: [testbench_08_24_2025_LDO_model_sim.m](../../legacy_code/testbenches/testbench_08_24_2025_LDO_model_sim.m)

## Watch Out For

- This is more specialized than `PassiveAvClass`.
