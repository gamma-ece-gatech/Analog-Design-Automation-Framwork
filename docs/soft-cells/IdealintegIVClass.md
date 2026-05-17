# `IdealintegIVClass`

## What It Is

`IdealintegIVClass` is a behavioral-only current-input integrator with:

- ideal current input that does not load the upstream stage
- a mock integration capacitance `Cint`
- user-assigned output impedance `Rout`
- user-assigned output capacitance `CL`

It does not run sizing logic and is not intended for transistor-level netlisting.

## Signal Picture

```mermaid
flowchart LR
    A["Current Input"] --> B["IdealintegIVClass"]
    B --> C["Integrated Voltage Output"]
```

## When To Use It

- You want an ideal `current -> voltage` integrator in a system model.
- You want to study loop behavior without invoking active-integrator synthesis.
- You want a simple integrator abstraction with explicit output loading.

## Constructor

```matlab
integ = IdealintegIVClass(name, Cint, Rout, CL, differential, mymodel);
```

## Typical Example

```matlab
integ = IdealintegIVClass("integ1", 100e-15, 100e3, 1e-12, 1, mymodel);
```

## Behavior Summary

- `K = 1 / Cint`
- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`
- transfer function is `K / s`, with an added output pole at `1 / (2*pi*Rout*CL)` when both `Rout` and `CL` are finite

## Watch Out For

- This is not a synthesis-backed soft cell.
- `netlist_soft_cell_gen` skips it by design.
- If you need a realizable current-input integrator, use `integIVzClass` or `integIVoClass`.
