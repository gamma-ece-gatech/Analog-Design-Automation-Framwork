# `RCFBVoltageGainShellClass`

## What It Is

`RCFBVoltageGainShellClass` is a behavioral wrapper for a specific pattern:

- `RCnetSumFBClass`
- followed by one or more voltage-gain stages
- with the last gain stage feeding back into RC arm 2 of the RCnet

It replaces that internal loop with one shell block whose transfer
function follows a Miller-style approximation.

## Signal Picture

```mermaid
flowchart LR
    A["Upstream voltage source with Rout"] --> B["RCFBVoltageGainShellClass"]
    B --> C["Ideal voltage output"]
```

Internally, the shell approximates:

```mermaid
flowchart LR
    A["RCnet arm 1"] --> B["Summing node"]
    B --> C["Voltage gain chain"]
    C --> D["RCnet arm 2 feedback"]
    D --> B
```

## When To Use It

- You want a lighter behavioral model for an `RCnetSumFBClass` loop around
  a voltage-gain chain.
- You want upstream loading to stay outside the shell boundary.
- You want the shell transfer function to be driven by the detected
  upstream `Rout`, RC arm values, chain DC gain, and chain GBW.

## Constructor

```matlab
shell = RCFBVoltageGainShellClass(name, upstream_Rout, R_array, C_array, chain_dc_gain, chain_gbw, mymodel);
```

## Modeling Assumptions

- The input path is built from:
  upstream `Rout` in series with RC arm 1, shunted by a Miller-mapped
  version of RC arm 2.
- The feedback arm uses the negative-feedback Miller factor `1 + |A0|`,
  where `A0` is the detected voltage-chain DC gain magnitude.
- The shell then multiplies by the chain DC gain.
- A second pole is placed at the detected chain GBW.
- The shell input is open-circuit and the output is idealized for now.

## Transfer Function

Let

```text
Z1 = R1 || 1/(s*C1)
Z2 = R2 || 1/(s*C2)
Z2_in = Z2 / (1 + |A0|)
```

Then the input reduction is:

```text
H_in(s) = Z2_in / (Rout_upstream + Z1 + Z2_in)
```

and the shell model is:

```text
H_shell(s) = H_in(s) * A0 / (1 + s/omega_gbw)
omega_gbw = 2*pi*GBW_chain
```

If the downstream chain GBW is treated as infinite, the final pole term
is omitted and the shell reduces to `H_in(s) * A0`.

## See It In A Sample Flow

- [Amplifier_gm_rcfb_shell_experiment.m](../../examples/experiments/Amplifier_gm_rcfb_shell_experiment.m)

## Watch Out For

- This is a behavioral-only approximation.
- It is meant for the specific two-arm `RCnetSumFBClass` feedback motif.
- It does not yet participate in transistor-level netlisting.
- More generally, the routing-layer loop-gain tracer is sum-cell centric:
  in nested-loop topologies it can identify separate inner and outer
  closures, but the outer-loop trace keeps the inner loop embedded in the
  forward path instead of explicitly opening it first.
