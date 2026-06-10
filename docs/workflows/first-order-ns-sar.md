# First-Order Error-Feedback NS-SAR Workflow

This workflow documents the active 8-bit first-order error-feedback
noise-shaping SAR ADC model.

The model is behavioral and event driven. It is intended for architecture
debugging before transistor-level implementation.

For the bring-up checklist and failure modes found while building this
model, see [SAR And NS-SAR Modeling Pitfalls](ns-sar-modeling-pitfalls.md).

## Entry Points

Main zero-input and waveform script:

```matlab
examples/switched-capacitor/SC_sar_adc_8bit_5sample_5reserve_sample_script.m
```

Standalone 1024-sample FFT script:

```matlab
examples/switched-capacitor/SC_sar_adc_8bit_lvshift_fft_1024_direct_script.m
```

Run the FFT script from the repository root:

```bash
/Applications/MATLAB_R2025b.app/bin/matlab -batch "run('examples/switched-capacitor/SC_sar_adc_8bit_lvshift_fft_1024_direct_script.m')"
```

## Frame Schedule

The ADC uses a 19-phase frame:

```text
phases 1:5    sample input
phase 6       redistribute before first comparison
phases 7:14   8 SAR conversion trials
phases 15:19  reserved residue-sampling window
```

The output sample rate is:

```text
frame_rate = 10 MHz
```

The internal phase clock is:

```text
Fs = frame_rate * 19
```

## Core Blocks

The model uses:

- `SARLogicClass` for phase generation, bit-state sequencing, and result
  code generation
- `SCSARDACClass` for the event-mode CDAC top-plate behavior
- `SCLVShift1Class` between the CDAC output and comparator input
- `ClockedAvClass` for the residue gain path

`ClockedAvClass` is important because the residue gain must be eventful.
Using a continuous `IdealAvClass` in this loop creates direct-feedthrough
behavior that is not representative of the sampled design.

## Residue Feedback

`SCLVShift1Class` is wired in series:

```text
CDAC output VA -> LVShift1 -> comparator input VB
```

The flying capacitor is reset during the sampling phases:

```text
phi1_fly = phi_s
VA_set = 0
VB_set = 0
fly_delta = 0
```

The load capacitor samples the residue feedback in the reserved window:

```text
phi1_cl = phases 15:19
```

The model uses:

```text
Cfly:CL = 15:1
Vcla_next = -16 * VB_final
Vclb = 0
```

Since the LV-shift stored CL delta is:

```text
cl_delta = Vclb - Vcla
```

the requested polarity gives:

```text
cl_delta_next = 16 * VB_final
```

and the next-frame charge-sharing offset is:

```text
shared_delta = cl_delta_next / 16
             = VB_final
```

## Timing Boundaries

The residue path has two event boundaries.

First, the clocked gain samples `VB_final` at the start of the reserved
phase, so `Vcla` is available while `CL` is sampling:

```text
ClockedAvClass trigger edge = rising edge of reserved phase
```

Second, `SCLVShift1Class` stages the new CL sample for the next frame. If
`phi1_cl` overlaps `phi2`, the current `phi2` output is held while CL
samples. That means `Vcla` may change during phases 15:19, but `VB` must
not change because of that update.

The intended boundary is:

```text
current phi2:
    VB uses the already-active CL state

reserved phi1_cl:
    sample the next CL state

next phi2 rising edge:
    promote pending CL state into the active charge-sharing state
```

This avoids applying a just-sampled residue to the same conversion that
created it.

## FFT Run

The direct FFT script uses:

```text
N = 1024 samples
tone bin = 23
input frequency = frame_rate * 23 / 1024 = 224.609375 kHz
input amplitude = 0.5 V
```

The script builds a dedicated Simulink model:

```text
SC_sar_adc_8bit_lvshift_fft_1024.slx
```

and saves:

```text
dump/sc_sar_adc_8bit_lvshift_code_fft_n1024_bin23_direct.png
dump/sc_sar_adc_8bit_lvshift_code_fft_n1024_bin23_direct.fig
```

## Code Extraction Rule

For FFT analysis, use the final settled code value at the end of each
frame:

```matlab
final_codes(idx) = code_frame(end);
```

Do not use the first `done` sample. `done` indicates the conversion region
has completed, but the frame still includes reserved phases and the visible
code trace may settle later in the same frame.

The scripts still warn if `done` does not assert in a frame, but the FFT
sequence is taken from the final code value of each frame.

## Current Verification Checks

The workflow checks:

- the first conversion is a plain SAR conversion when no prior residue
  exists
- `Vcla` is zero before the first reserved window
- `VB` does not change during reserved phases while `Vcla` updates
- Simulink final frame codes match the code-level reference sequence for
  the FFT case

For the 1024-sample FFT run, the expected console summary includes matching
first and last code windows, for example:

```text
Reference: [128 136 145 154 162 169 175 181] ... [70 74 79 86 94 101 110 118]
Simulink:  [128 136 145 154 162 169 175 181] ... [70 74 79 86 94 101 110 118]
```
