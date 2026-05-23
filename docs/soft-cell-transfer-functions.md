# Soft-Cell Transfer-Function Math Reference

This page documents the behavioral transfer functions of the current
soft-cell library in math terms.

It is intentionally about the modeled equations, not the MATLAB plumbing.

Use it when you want to answer questions like:

- What is the small-signal transfer function of this cell?
- Is this cell modeled as a gain, an integrator, a delay, or a sum of
  multiple paths?
- Which poles and zeros are part of the initial constructor model?
- Which poles and zeros only appear after loading is applied?

## Reading Convention

Most formulas below describe the constructor-level model first, then note
the common load-dependent refinements.

Notation:

- `s = j*omega` is the Laplace variable
- `omega_p = 2*pi*f_p`
- `omega_z = 2*pi*f_z`
- `A0` is a low-frequency voltage gain
- `gm` is transconductance
- `Rm` is transimpedance
- `K` is the integrator or differentiator scale used by the class

When a block has multiple inputs, this page describes one transfer path
per input arm.

## Global Pattern

There are four recurring mathematical patterns in the library:

1. ideal source/probe placeholders:
   `H(s) = 1`
2. one-path analog blocks:
   `H(s) = numerator(s) / denominator(s)`
3. multi-arm summing blocks:
   `y(s) = sum_i H_i(s) * u_i(s)`
4. timing-driven comparator blocks:
   response is modeled mainly as input summation plus delay

The routed system response is formed by connecting these cell-level models
and then updating some of them for interstage loading.

## Sources, Sinks, and Containers

### `SineSource`, `PulseSource`, `ImpulseSource`, `ConstSource`

For AC transfer-function assembly, the source cells are modeled as:

```text
H(s) = 1
```

That means they inject a named signal into the routed graph without adding
their own frequency shaping.

Their time-domain waveform behavior lives in the Simulink realization, not
in the AC transfer function.

### `IVSink`

For transfer-function assembly, the sink is also modeled as:

```text
H(s) = 1
```

Its main mathematical role is not gain shaping. It contributes endpoint
loading through its `Rload` and `Cload`, which upstream cells absorb into
their own transfer functions.

### `HierarchyCellClass`

The hierarchy container has no intrinsic transfer behavior:

```text
H(s) = 1
```

Its children carry the real dynamics.

## Core Gain and Integrator Cells

### `GmClass`

Constructor-level model:

```text
H(s) = gm
```

If output loading creates a finite output pole, the model becomes:

```text
H(s) = gm / (1 + s/omega_p)
omega_p = 1 / (Rout * Cout)
```

So `GmClass` is a transconductance with an optional first-order output
pole.

### `IdealGmClass`

Same form as the active `GmClass`, but with user-specified ideal
parameters:

```text
H(s) = gm
```

or, when both `Rout` and `CL` are finite:

```text
H(s) = gm / (1 + s/omega_p)
omega_p = 1 / (Rout * CL)
```

### `ActiveAvClass`

There are two constructor-level cases.

Single-stage / buffer-like case:

```text
H(s) = A0
```

Two-stage case with compensation pole:

```text
H(s) = A0 / (1 + s/omega_fs)
omega_fs = 1 / (Rs * Cs)
```

If output loading later creates a finite output pole, the effective model
becomes:

```text
H(s) = A0 / ((1 + s/omega_fs) * (1 + s/omega_out))
omega_out = 1 / (Rout * Cout)
```

For single-stage cases, only the output pole term is added.

### `IdealAvClass`

Constructor-level model:

```text
H(s) = A0
```

This ideal class does not add its own pole in the constructor.

### `PassiveAvClass`

The initial form depends on the chosen passive topology.

Plain divider:

```text
H(s) = A0
```

Resistive divider with feed-forward zero:

```text
H(s) = A0 * (1 + s/omega_zc)
omega_zc = 2*pi*zc
```

Capacitive-divider cases can later gain an output pole and an effective
coupling zero when output loading is resolved. In practice the loaded form
is treated like:

```text
H(s) ~ A0 * (1 + s/omega_zc) / (1 + s/omega_out)
```

with both `A0` and `omega_zc` updated from the resolved divider loading.

### `integIVzClass`

Constructor-level model:

```text
H(s) = K / s
```

If output capacitance creates the modeled non-dominant pole:

```text
H(s) = K / (s * (1 + s/omega_fnd))
omega_fnd = |gm| / Cout
```

So this class is an ideal current-to-voltage integrator at low frequency,
with one extra high-frequency pole when loaded.

### `IdealintegIVClass`

Same form, but with ideal user-specified parameters:

```text
H(s) = K / s
K = 1 / Cint
```

When `Rout` and `CL` are finite:

```text
H(s) = K / (s * (1 + s/omega_fnd))
omega_fnd = 1 / (Rout * CL)
```

### `integIVoClass`

Constructor-level model:

```text
H(s) = K / (s * (1 + s/omega_fnd))
omega_fnd = (1 + |A0|) / (Rs * Cs)
```

Compared with `integIVzClass`, this low-output-impedance version starts
with the non-dominant pole already included.

### `integVVClass`

Constructor-level model:

```text
H(s) = A0 / ((1 + s/omega_BW) * (1 + s/omega_fnd))
omega_BW  = 1 / (R * C * (1 + A0))
omega_fnd = (1 + A0) / (Rs * Cs)
```

This is the closed-loop voltage-domain integrator approximation used by
the class.

The parameter `K` is used during sizing, but the stored transfer function
is expressed in terms of the realized closed-loop gain and the two pole
locations above.

### `diffVVClass`

Constructor-level model:

```text
H(s) = K_eff * s / ((1 + s/omega_BW) * (1 + s/omega_fnd))
```

where the constructor computes

```text
K_eff = A0 * R * C / (1 + A0)
omega_BW  = (1 + A0) / (R * C)
omega_fnd = 1 / (Rs * Cs)
```

So `diffVVClass` is the differentiator counterpart of `integVVClass`,
with a zero at the origin and two finite poles.

### `RmClass`

Constructor-level model:

```text
H(s) = Rm / ((1 + s/omega_fs) * (1 + s/omega_out))
```

with

```text
omega_fs  = 2*pi*fs
omega_out = 2*pi*fout
```

This is the library's main active transimpedance approximation: a
finite-gain inverting current-to-voltage stage with two poles.

### `TheveninClass`

This adapter converts a current-domain source into a voltage-domain one by
using the propagated upstream resistance as the transimpedance gain.

Initial / updated gain law:

```text
H(s) = Rth_eff
```

If output loading creates a pole:

```text
H(s) = Rth_eff / (1 + s/omega_p)
omega_p = 1 / (Rth_eff * Cout)
```

The key point is that `Rth_eff` is not a fixed input argument. It is the
effective Thevenin resistance after upstream propagation and any resolved
parallel output loading.

### `NortonClass`

This adapter converts a voltage-domain source into a current-domain one by
using the propagated upstream resistance as a Norton shunt resistance.

Its gain law is:

```text
H(s) = gm_N = 1 / Rn
```

No explicit pole is added by the class itself. Downstream current-domain
loading is handled in the receiving block.

### `integCoClass`

This class models an output capacitor with ESR.

Constructor-level model:

```text
H(s) = 1 + s/omega_zco
omega_zco = 1 / (Resr * Co)
```

As loading is resolved, the class may also add:

- a capacitor pole from the resolved parallel resistance at the output
- a further loading pole associated with extra downstream capacitance

So the loaded form is approximately:

```text
H(s) ~ (1 + s/omega_zco) / ((1 + s/omega_fo) * (1 + s/omega_fld))
```

when both additional poles are present.

## Summing, Mixing, and Feedback Cells

## General multi-arm form

For multi-input cells, the behavioral law is:

```text
y(s) = sum_i H_i(s) * u_i(s)
```

Each arm has its own `H_i(s)`.

### `CurrentSumClass`

Constructor-level model:

```text
y(s) = Ai1 * i1(s) + Ai2 * i2(s)
```

If output loading creates a pole:

```text
y(s) = (Ai1 * i1(s) + Ai2 * i2(s)) / (1 + s/omega_p)
omega_p = 1 / (Rout * Cout)
```

As virtual-ground loading is resolved, the arm gains are updated from the
effective output resistance:

```text
Aii ~ Rin_i / Rout_eff
```

### `RCnetSumFBClass`

Two-arm RC summing law:

```text
y(s) = H1(s) * u1(s) + H2(s) * u2(s)
```

with per-arm constructor rules:

- if `fz_i = inf`:
  `H_i(s) = A_i`
- if `fz_i = 0`:
  `H_i(s) = A_i * s`
- if `fz_i` is finite:
  `H_i(s) = A_i * (1 + s/omega_zi)`

If the block has finite bandwidth:

```text
H_i_loaded(s) = H_i(s) / (1 + s/omega_BW)
omega_BW = 2*pi*BW
```

So each input arm is an RC-shaped feedforward path into one common output
pole.

### `RCnetNSumClass`

Same math as `RCnetSumFBClass`, but for `N >= 2` input arms:

```text
y(s) = sum_{i=1..N} H_i(s) * u_i(s)
```

with each `H_i(s)` taking one of:

```text
A_i
A_i * s
A_i * (1 + s/omega_zi)
```

and all arms optionally sharing:

```text
1 / (1 + s/omega_BW)
```

### `RCFBShuntShuntClass`

This shell is defined directly from impedances.

Let:

```text
Z1    = R1 || 1/(s*C1)
Z2    = R2 || 1/(s*C2)
Zload = RL || 1/(s*CL)
Zs    = Rout_upstream + Z1
Zx    = Zs || Z2 || Zload
```

Then the two arm transfer paths are:

```text
H1(s) = Vout / V1 = Zx / Zs
H2(s) = Vout / V2 = Zx / Z2
```

and the overall shell output is:

```text
Vout(s) = sign1 * H1(s) * V1(s) + sign2 * H2(s) * V2(s)
```

where the signs come from `op_array`.

### `RCFBVoltageGainShellClass`

This shell collapses an RC feedback arm plus a downstream gain chain.

The input RC reduction is built as:

```text
Z1 = R1 || 1/(s*C1)
Z2 = R2 || 1/(s*C2)
Z2_in = Z2 / (1 + |A0|)
```

Then the shell input factor is:

```text
H_in(s) = Z2_in / (Rout_upstream + Z1 + Z2_in)
```

The final shell law is:

```text
H_shell(s) = H_in(s) * A0 / (1 + s/omega_gbw)
omega_gbw = 2*pi*GBW_chain
```

if a finite chain GBW is available.

Without that finite GBW term:

```text
H_shell(s) = H_in(s) * A0
```

### `MvClass`

This is a two-input differential-to-single-ended mixer with asymmetric arm
models.

Positive-side arm:

```text
H1(s) = A0 * (1 + s/omega_zmx) / ((1 + s/omega_fs) * (1 + s/omega_pm))
```

Negative-side arm:

```text
H2(s) = -A0 / (1 + s/omega_fs)
```

If output loading creates another pole, both paths are multiplied by:

```text
1 / (1 + s/omega_out)
```

So the mixer is explicitly not symmetric between its two differential
inputs.

### `SpClass`

This is the base tunable two-arm pass / conductance family.

Its subclasses define the numerators, but the common loaded form is:

```text
y(s) = H1(s) * u1(s) + H2(s) * u2(s)
```

with an optional shared output pole:

```text
1 / (1 + s/omega_BW)
```

and a bypass zero on arm 1 controlled by `zby`.

### `GpClass`

For the current-output form:

```text
H1(s) = Ai1 * (1 + s/omega_zby),   Ai1 = -Gpo
H2(s) = Ai2,                        Ai2 = (1 + Gpo*Rpo) / Rpo
```

If output loading creates a pole, both arms are multiplied by:

```text
1 / (1 + s/omega_BW)
```

### `RpvClass`

For the voltage-output form:

```text
H1(s) = Av1 * (1 + s/omega_zby),   Av1 = -Gpo * Rpo_eff
H2(s) = Av2
```

with the constructor-level unloaded gain:

```text
Av2 = 1 + Gpo*Rpo
```

and loaded versions recomputed from the resolved parallel output load.

Both paths can also inherit the shared output pole term
`1 / (1 + s/omega_BW)`.

### `RdacClass`

`RdacClass` is a weighted multi-input current DAC:

```text
y(s) = sum_{i=1..N} A_i * d_i(s)
```

where each `d_i` is one thermometer arm input.

The arm gains are computed from the RDAC sizing and calibration flow.
In the constructor they are normalized through:

```text
A_i = (FSR/2) * (R_i / (R_u * N * Rout))
```

for the thermometer-coded case implemented here.

If output loading creates a pole, every arm is multiplied by:

```text
1 / (1 + s/omega_BW)
```

## Comparison and Data-Conversion Cells

### `CompClass`

This class is not modeled as a detailed linear gain transfer function.
Its behavioral AC/timing abstraction is:

- differential input summation
- poles inferred from sizing
- final decision behavior represented mainly through a common delay

The delay is set from:

```text
tp_SR  = (VOH - VOL) / (2 * SR)
tp_lin = 1 / (omega_fs * sqrt(fout/fs))
tpp    = max(tp_SR, tp_lin)
```

and the transfer object is updated with:

```text
IODelay = tpp
```

So the most important mathematical quantity for `CompClass` is its
propagation delay, not a standalone `A(s)` formula.

### `ClkCompClass`

This class uses an even simpler timing abstraction:

```text
IODelay = tp
```

The transfer-function graph treats it as a two-input comparison interface
with explicit delay rather than a detailed regenerative gain law.

## Practical Interpretation

If you are auditing a block mathematically, the fastest classification is:

- `H(s) = 1`: source, sink, or container placeholder
- `gain / poles`: amplifier, transconductor, or transimpedance stage
- `K/s` or `K*s`: integrator or differentiator family
- `sum_i H_i(s) u_i(s)`: adder, DAC, mixer, or RC feedback network
- `delay`: comparator family

That classification matches the active codebase much better than assuming
every soft cell is just one scalar first-order transfer function.
