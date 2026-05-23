# `IdealGmClass`

## What It Is

`IdealGmClass` is a behavioral-only transconductance block with:

- open-circuit input
- fixed transconductance gain
- user-assigned output impedance `Rout`
- user-assigned output capacitance `CL`

It does not run sizing logic and is not intended for transistor-level netlisting.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["IdealGmClass"]
    B --> C["Current Output"]
```

## When To Use It

- You want an ideal `voltage -> current` stage in a system model.
- You want to study loop behavior without invoking OTA synthesis.
- You already know the intended transconductance and output loading assumptions.

## Constructor

```matlab
gm = IdealGmClass(name, Gm, Rout, CL, mymodel);
```

## Typical Example

```matlab
gm = IdealGmClass("gm1", 1e-3, 100e3, 1e-12, mymodel);
```

## Transfer Function

The ideal transconductance law is:

```text
H(s) = gm
```

When both `Rout` and `CL` are finite, the class adds the output pole:

```text
H(s) = gm / (1 + s/omega_p)
omega_p = 1 / (Rout * CL)
```

This class also assumes:

- `Rin = Inf`
- `Cin = 0`
- `Rout` is the assigned output impedance facing downstream
- `Cout = CL`

## Watch Out For

- This is not a synthesis-backed soft cell.
- `netlist_soft_cell_gen` skips it by design.
- If you need a realizable transconductor, use `GmClass`.
