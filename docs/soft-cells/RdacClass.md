# `RdacClass`

## What It Is

`RdacClass` is a thermometer-coded resistor DAC model with current output.
It is the main DAC block used in the repository’s quantized feedback examples.

## Signal Picture

```mermaid
flowchart LR
    A["Digital Inputs"] --> B["RdacClass"]
    B --> C["Current Output"]
```

## When To Use It

- You need a feedback DAC in a modulator loop.
- You want a soft cell that naturally accepts multiple digital decisions and returns a current.

## Constructor

```matlab
rdac = RdacClass(name, B, FSR, Rout_total, differential, mymodel);
```

## Typical Example

```matlab
rdac = RdacClass("rdac", QTZ_b, FSR, Rsum, 1, mymodel);
series_route(rdac, 1, sum1, 2, mymodel);
```

## API Functions

Common functions you are likely to call after construction:

```matlab
rdac.eval_rdac_gain()
rdac.set_Fs(fs_hz)
rdac.set_BW(new_bw_hz)
rdac.modify_Rout(new_rout)
rdac.modify_Cout(new_cout)
rdac.load_Rout(extra_rout)
rdac.load_Cout(extra_cout)
rdac.unload_Cout()
rdac.enable_tpp_tpm()
rdac.disable_tpp_tpm()
rdac.set_tpp_tpm(tpp_seconds, tpm_seconds)
```

What they are for:

- `eval_rdac_gain()`: inspect the effective arm gains of the current DAC configuration.
- `set_Fs(...)`: provide the sample rate used by timing-dependent behavioral assumptions.
- `set_BW(...)`: directly set the DAC output bandwidth pole.
- `modify_Rout(...)`, `modify_Cout(...)`, `load_Rout(...)`, and `load_Cout(...)`: update output loading assumptions.
- `enable_tpp_tpm()`, `disable_tpp_tpm()`, and `set_tpp_tpm(...)`: control explicit positive and negative edge timing when you need edge-aware behavioral delay.

## Transfer Function

`RdacClass` is a weighted multi-input DAC:

```text
y(s) = sum_{i=1..N} A_i * d_i(s)
```

where each `d_i` is one thermometer arm input.

For the implemented thermometer case, the arm gains are calibrated from:

```text
A_i = (FSR/2) * (R_i / (R_u * N * Rout))
```

If output loading creates a pole, every arm is multiplied by:

```text
1 / (1 + s/omega_BW)
```

## Good Match

- CT delta-sigma feedback paths
- Behavioral DAC experiments

## See It In A Sample Flow

- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m)

## Watch Out For

- This is specifically a resistor DAC with thermometer coding.
- The output type is current, so route it into a current-compatible node.
