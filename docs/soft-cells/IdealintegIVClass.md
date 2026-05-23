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

## Transfer Function

The ideal current-input integrator law is:

```text
H(s) = K / s
K = 1 / Cint
```

When `Rout` and `CL` are both finite, the class adds:

```text
H(s) = K / (s * (1 + s/omega_fnd))
omega_fnd = 1 / (Rout * CL)
```

This class also assumes:

- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`

## Watch Out For

- This is not a synthesis-backed soft cell.
- `netlist_soft_cell_gen` skips it by design.
- If you need a realizable current-input integrator, use `integIVzClass` or `integIVoClass`.
