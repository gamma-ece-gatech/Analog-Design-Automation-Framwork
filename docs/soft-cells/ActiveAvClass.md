# `ActiveAvClass`

## What It Is

`ActiveAvClass` is the main active voltage-gain block in the framework.
It behaves like an op-amp-style gain element or buffer, depending on what the sizing step can support.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["ActiveAvClass"]
    B --> C["Voltage Output"]
```

## When To Use It

- You want a general-purpose voltage amplifier.
- You are building an active filter around an op-amp-like block.

## Constructor

```matlab
Av0 = ActiveAvClass("Av0", -Av_min, GBW, Csr, CL + C5r, "N", 1, mymodel);
```

## Typical Example

```matlab
Av1 = ActiveAvClass("Av1", -Av_min, GBW, Cst, C1t, "N", 1, mymodel);
Av1.set_VOCM(VCM);
```

## API Functions

Common functions you are likely to call after construction:

```matlab
Av1.set_VICM(vicm)
Av1.set_VOCM(vocm)
Av1.set_fs(fs_hz)
Av1.set_fout(fout_hz)
Av1.ignore_fs()
Av1.ignore_fout()
Av1.modify_Cs(new_cs)
Av1.modify_Rout(new_rout)
Av1.modify_Cout(new_cout)
Av1.load_Cout(extra_cout)
Av1.unload_Cout()
```

What they are for:

- `set_VICM(...)` and `set_VOCM(...)`: update common-mode assumptions used by the active stage and its output biasing.
- `set_fs(...)` and `set_fout(...)`: set sampling or output frequency assumptions used by timing-related internal estimates.
- `ignore_fs()` and `ignore_fout()`: explicitly disable those frequency-derived constraints.
- `modify_Cs(...)`: change the compensation capacitor used by the active RC loop model.
- `modify_Rout(...)`, `modify_Cout(...)`, `load_Cout(...)`, and `unload_Cout()`: adjust output loading and the resulting output pole.

Back-annotation helpers also exist when you want measured internal values to replace predicted ones:

```matlab
Av1.backannotate_gm_OTA(measured_gm)
Av1.backannotate_gm_buffer(measured_gm_buffer)
Av1.backannotate_Rs(measured_rs)
Av1.backannotate_Cs(measured_cs)
```

## Transfer Function

There are two constructor-level cases.

Single-stage or buffer-like case:

```text
H(s) = A0
```

Two-stage case with compensation pole:

```text
H(s) = A0 / (1 + s/omega_fs)
omega_fs = 1 / (Rs * Cs)
```

If output loading later creates a finite output pole, the effective model
is multiplied by:

```text
1 / (1 + s/omega_out)
omega_out = 1 / (Rout * Cout)
```

## Implementation Idea

```mermaid
flowchart LR
    A["Voltage In"] --> B["Buffer If Possible"]
    B --> C["Voltage Out"]
    A --> D["Fallback: OTA + Buffer"]
    D --> C
```

## Good Match

- Rauch filters
- Tow-Thomas filters
- General voltage-domain loops

## See It In A Sample Flow

- [Analog_filter_sample_script.m](../../Analog_filter_sample_script.m)

## Watch Out For

- The requested gain and speed may force a two-stage implementation.
- If passive attenuation is enough, `PassiveAvClass` is often simpler.
