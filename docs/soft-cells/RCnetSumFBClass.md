# `RCnetSumFBClass`

## What It Is

`RCnetSumFBClass` is a two-input RC feedback summing network.
It is one of the core building blocks for active filter synthesis in this repository.

## Signal Picture

```mermaid
flowchart LR
    A["Input Arm 1"] --> C["RCnetSumFBClass"]
    B["Input Arm 2"] --> C
    C --> D["Feedback Summing Node Output"]
```

## When To Use It

- You need a two-arm feedback network around an amplifier or integrator.
- You want resistor and capacitor arms represented as one soft cell instead of discrete bookkeeping.

## Constructor

```matlab
sumfb = RCnetSumFBClass(name, op_array, R_array, C_array, RL, CL, output_type, differential, mymodel);
```

## Typical Example

```matlab
sum_outer = RCnetSumFBClass("sum_outer", {"+", "+"}, [R1r R4r], [0 0], Inf, C2r, "voltage", 1, mymodel);
```

## API Functions

Common functions you are likely to call after construction:

```matlab
sumfb.set_Av(arm_gain, arm_index)
sumfb.set_BW(new_bw_hz)
sumfb.set_VICM(vicm, arm_index)
sumfb.set_VOCM(vocm)
sumfb.get_Rin(arm_index)
sumfb.get_Cin(arm_index)
sumfb.load_Rin(extra_rin, arm_index)
sumfb.load_Cin(extra_cin, arm_index)
sumfb.load_Cout(extra_cout)
sumfb.unload_Cout()
```

What they are for:

- `set_Av(..., arm_index)`: retune one input arm weight without rebuilding the whole block.
- `set_BW(...)`: set the common output pole shared by all arms.
- `set_VICM(..., arm_index)` and `set_VOCM(...)`: propagate common-mode assumptions into the block.
- `get_Rin(...)` and `get_Cin(...)`: inspect the currently loaded input impedance seen by a given arm.
- `load_Rin(...)`, `load_Cin(...)`, and `load_Cout(...)`: add resolved loading from connected blocks.
- `unload_Cout()`: remove a previously added output-pole loading assumption.

## Transfer Function

This is a two-input weighted RC sum:

```text
y(s) = H1(s) * u1(s) + H2(s) * u2(s)
```

For each arm `i`:

- if `fz_i = inf`, `H_i(s) = A_i`
- if `fz_i = 0`, `H_i(s) = A_i * s`
- if `fz_i` is finite, `H_i(s) = A_i * (1 + s/omega_zi)`

If the block has finite output bandwidth, both arms are multiplied by:

```text
1 / (1 + s/omega_BW)
omega_BW = 2*pi*BW
```

## Good Match

- Rauch filters
- Compact two-path feedback networks

## See It In A Sample Flow

- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)

## Watch Out For

- This class is specialized for direct feedback use.
- It supports only two arms; use `RCnetNSumClass` for larger sums.
