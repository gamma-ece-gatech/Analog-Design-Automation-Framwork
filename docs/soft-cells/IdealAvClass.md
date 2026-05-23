# `IdealAvClass`

## What It Is

`IdealAvClass` is a behavioral-only voltage amplifier with:

- open-circuit input
- fixed voltage gain
- user-assigned output impedance `Rout`
- user-assigned output capacitance `CL`

It does not run sizing logic and is not intended for transistor-level netlisting.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["IdealAvClass"]
    B --> C["Voltage Output"]
```

## When To Use It

- You want an ideal amplifier placeholder in a system model.
- You want to study loop behavior without invoking synthesis.
- You want a voltage gain block with explicit output loading assumptions.

## Constructor

```matlab
av = IdealAvClass(name, gain, Rout, CL, differential, mymodel);
```

## Typical Example

```matlab
CL = 1e-12;
av = IdealAvClass("av", 20, 100e3, CL, 1, mymodel);
```

## Transfer Function

The ideal voltage-gain law is:

```text
H(s) = A0
```

This class also assumes:

- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`

## Watch Out For

- This is not a synthesis-backed soft cell.
- `netlist_soft_cell_gen` skips it by design.
- If you need a realizable active implementation, use `ActiveAvClass`.
