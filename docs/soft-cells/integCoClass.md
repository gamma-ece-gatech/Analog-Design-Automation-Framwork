# `integCoClass`

## What It Is

`integCoClass` models an output capacitor with ESR as an explicit soft cell.
It is less a “general integrator” and more a formal output-load model.

## Signal Picture

```mermaid
flowchart LR
    A["Upstream Output Node"] --> B["integCoClass"]
    B --> C["Capacitive Load with ESR"]
```

## When To Use It

- You want the output capacitor itself to be part of the soft-cell graph.
- You care about ESR zero behavior at the output.

## Constructor

```matlab
co = integCoClass(name, Co, Resr, input_type, mymodel);
```

## Typical Example

```matlab
co = integCoClass("co1", 10e-12, 1, "voltage", mymodel);
```

## Good Match

- Output-stage load modeling
- ESR-aware output-node studies

## See It In A Sample Flow

- No current top-level sample script uses `integCoClass`.
- Closest working example: [testbench_08_24_2025_LDO_model_sim.m](../../legacy_code/testbenches/testbench_08_24_2025_LDO_model_sim.m)

## Watch Out For

- This is intended to live at the end of a chain.
- If you only need a simple capacitive load, `IVSink` is usually enough.
