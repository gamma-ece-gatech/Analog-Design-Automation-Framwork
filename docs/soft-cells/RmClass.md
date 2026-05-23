# `RmClass`

## What It Is

`RmClass` is a transimpedance stage.
It converts input current into output voltage using an active feedback-style implementation.

## Signal Picture

```mermaid
flowchart LR
    A["Current Input"] --> B["RmClass"]
    B --> C["Voltage Output"]
```

## When To Use It

- You want current-to-voltage conversion with more structure than a simple resistor.
- You want transimpedance behavior in the same soft-cell framework as the other analog blocks.

## Constructor

```matlab
rm = RmClass(name, Rm_min, Av_min, BW_min, Cs, expected_CL, differential, mymodel);
```

## Typical Example

```matlab
rm = RmClass("rm1", -10e3, 50, 10e6, 100e-15, 2e-12, 1, mymodel);
```

## Transfer Function

Constructor-level model:

```text
H(s) = Rm / ((1 + s/omega_fs) * (1 + s/omega_out))
omega_fs  = 2*pi*fs
omega_out = 2*pi*fout
```

So `RmClass` is modeled as an inverting current-to-voltage stage with two
finite poles: one internal op-amp pole and one output pole.

## Good Match

- Sensor-front-end concepts
- Current-domain signal chains that need a voltage-domain handoff

## See It In A Sample Flow

- No current top-level sample script uses `RmClass`.
- Closest concept appears in CT modulator legacy experiments where a current input is translated before comparison: [testbench_03_15_2026_CTMOD2.m](../../legacy_code/testbenches/testbench_03_15_2026_CTMOD2.m)

## Watch Out For

- This class only supports negative transimpedance.
- It is less exercised in the current sample scripts than the OTA and filter cells.
