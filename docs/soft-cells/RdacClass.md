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
