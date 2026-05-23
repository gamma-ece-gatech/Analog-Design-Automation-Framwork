# `RCFBShuntShuntClass`

## What It Is

`RCFBShuntShuntClass` is a two-input behavioral RC feedback shell for the
specific shunt-shunt model used in the RCFB experiments.

Port 1 is the signal input. It does not shunt-load the previous block, but
it does reuse that block's `Rout` as the series source resistance seen by
the shell. Port 2 is the feedback input and loads the previous block with
`R2 || C2`.

## Signal Picture

```mermaid
flowchart LR
    A["Port 1: signal voltage"] --> B["Iin = Vin / Zs"]
    C["Port 2: feedback voltage"] --> D["I2 = V2 / (R2 || C2)"]
    B --> E["RCFBShuntShuntClass"]
    D --> E
    E --> F["Voltage output"]
```

## Transfer Model

With

- `Z1 = R1 || 1/(sC1)`
- `Z2 = R2 || 1/(sC2)`
- `Zs = Rout_upstream + Z1`
- `Zx = Zs || Z2 || ZL`
- `ZL = RL || 1/(sCL)`

the shell uses:

- `Vout/V1 = Zx / Zs`
- `Vout/V2 = Zx / Z2`

When `RL = inf` and `CL = 0`, this reduces to the exact shunt-shunt form
you described.

In signal-flow form, the shell output is:

```text
Vout(s) = sign1 * (Zx/Zs) * V1(s) + sign2 * (Zx/Z2) * V2(s)
```

where the signs come from `op_array`.

## Constructor

```matlab
sumfb = RCFBShuntShuntClass(name, op_array, R_array, C_array, RL, CL, "voltage", differential, mymodel);
```

## When To Use It

- You want a compact behavioral shell for a two-arm shunt-shunt RC
  feedback experiment.
- You want port 1 to inherit upstream `Rout` without adding a direct shunt
  load at that node.
- You want port 2 to behave like a real `R2 || C2` feedback load.

## Watch Out For

- This class is behavioral only.
- It keeps the output idealized, so downstream loading is intentionally
  left outside the shell model.
- It is specialized for exactly two input arms.
