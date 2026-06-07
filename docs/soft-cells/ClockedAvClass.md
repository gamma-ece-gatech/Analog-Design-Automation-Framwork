# `ClockedAvClass`

## What It Is

`ClockedAvClass` is a behavioral-only voltage gain with a held output. It
samples its voltage input on a selected clock edge and holds:

```text
vout[k+1] = Av * vin[k]
```

between clock edges.

## When To Use It

- You need an ideal gain element in a sampled-data feedback path.
- You need to break direct feedthrough that a continuous `IdealAvClass` would create.
- You want a latch-like residue or sampled voltage gain model.

## Constructor

```matlab
av = ClockedAvClass(name, gain, Rout, CL, differential, clock_phase, model);
av = ClockedAvClass(name, gain, Rout, CL, differential, clock_phase, model, initial_output, trigger_edge);
```

`trigger_edge` is `"falling"` by default. Use `"rising"` when the value should
update at the beginning of a clock pulse.

## Ports

- input 1: `vin`
- input 2: `clk`
- output 1: `vout`

## Typical Example

```matlab
av = ClockedAvClass("residue_gain16", -16, Inf, 0, 1, residue_phase, mymodel, 0, "rising");
```

Wire the residue signal to `vin`, the residue latch phase to `clk`, and use
`vout` as the clocked gain result.

## Watch Out For

- This is not a transistor-level amplifier.
- The transfer-function metadata is still the ideal constant gain; the
  Simulink block adds sampled-data timing behavior.
- The block outputs the previous held value during the same solver step in
  which it detects the update edge, which intentionally breaks direct
  feedthrough loops.
