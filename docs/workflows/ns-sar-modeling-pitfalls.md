# SAR And NS-SAR Modeling Pitfalls

This note records the practical pitfalls encountered while building the
plain SAR and first-order error-feedback noise-shaping SAR models.

The goal is to make the next debug pass faster: when a waveform looks
wrong, check these boundaries before changing the architecture.

## 1. Keep The Plain SAR Baseline Available

The first conversion of the noise-shaping SAR must behave like the plain
SAR because there is no prior residue yet.

For zero input, the first conversion should show the normal binary-search
staircase at the comparator input:

```text
0.5, 0.25, 0.125, ...
```

and should produce the plain SAR midscale result. If frame 1 is already
wrong, do not debug residue-feedback math first. Check the base SAR loop:

```text
SAR logic bit states -> CDAC -> comparator -> SAR logic latch
```

## 2. Comparator And SAR Logic Must Be Eventful

The SAR loop works only when the comparator decision is latched at a
well-defined data boundary.

The final model keeps the raw comparator output connected to SAR logic and
uses the SAR logic `cmp_latch` input for data capture:

```text
cmp_ideal/1 -> logic1/1
phi_convert_or/1 -> logic1/2
```

Avoid adding a second external comparator latch in front of SAR logic. A
double latch can make the first conversion miss the expected successive
approximation sequence.

## 3. Check SAR Logic Output Port Numbers

The SAR logic block outputs the normal signals first and puts custom phase
decode output after them.

For the current SAR logic block:

```text
logic1/10 = trial_bit
logic1/11 = custom_phases
```

The reserved post-conversion pulse must use `logic1/11`, not `logic1/10`.

Using `logic1/10` accidentally clocks residue sampling with the trial-bit
numeric output. That makes `Vcla` nonzero during conversion and corrupts
frame 1.

## 4. Do Not Let A Continuous Gain Close The Residue Loop

Using `IdealAvClass` in the residue path creates direct-feedthrough
behavior:

```text
VB -> gain -> Vcla -> LVShift1 -> VB
```

Use `ClockedAvClass` for residue gain instead. It has an explicit held
output, so the feedback value is sampled at a clock edge and held between
edges.

For the current NS-SAR model:

```text
ClockedAvClass gain = -16
trigger edge = rising edge of reserved phase
```

This implements:

```text
Vcla_next = -16 * VB_final
Vclb = 0
```

## 5. Vcla Must Be Available Before CL Samples

`LVShift1` samples the CL branch during reserved phases 15:19. Therefore,
the clocked residue gain must update at the start of that reserved window,
not at the end.

Wrong timing:

```text
ClockedAvClass trigger edge = falling edge of reserved phase
```

This updates `Vcla` too late for the same reserved-window CL sample.

Correct timing:

```text
ClockedAvClass trigger edge = rising edge of reserved phase
```

Now `Vcla` is available while `phi1_cl` is high, and CL samples it at the
end of the reserved window.

## 6. Isolate Current Phi2 From Newly Sampled CL State

`phi2` overlaps the reserved `phi1_cl` window in this model. That overlap
is allowed, but it needs careful event ordering.

During the current `phi2`, `VB` must use only the already-active CL state:

```text
VB = VA + shared_delta_active
```

When `Vcla` changes during reserved phases 15:19, the current `VB` should
not move. The new `Vcla/Vclb` sample is staged as a pending CL state and is
promoted only at the next `phi2` rising edge.

Useful check:

```text
reserved_vb_range should be 0
reserved_vcla_range may be nonzero
```

## 7. Cfly Is Not Removed During Sampling

During `phi_s`, `Cfly` is still present. It is charged to zero differential
voltage:

```text
VA_set = 0
VB_set = 0
fly_delta = VB_set - VA_set = 0
```

With `Cfly:CL = 15:1`, the next-frame CL residue contribution is divided
by 16 during charge sharing:

```text
shared_delta = (Cfly * 0 + CL * cl_delta) / (Cfly + CL)
             = cl_delta / 16
```

This is why a `-16` gain into `Vcla` is used to get a one-residue feedback
term at `VB`.

## 8. Use The Final Frame Code For FFT

For output-code FFT analysis, do not take the first sample where `done`
asserts. The code trace can still settle later in the reserved portion of
the frame.

Use the final code value before the next frame starts:

```matlab
final_codes(idx) = code_frame(end);
```

The script should still warn if `done` never asserts, but `done` is not the
code-extraction sample point for FFT.

## 9. Distinguish Output Sample Rate From Phase Clock

The SAR frame rate is the ADC output sample rate:

```text
frame_rate = 10 MHz
```

The internal phase clock is:

```text
Fs = frame_rate * Nphases
```

For the 1024-sample output-code FFT, the coherent input tone uses the ADC
output sample rate:

```text
fin = frame_rate * 23 / 1024
```

Using the internal phase clock for `fin` would create the wrong input tone
for an output-code FFT.

## 10. Recommended Debug Order

When the NS-SAR waveform looks wrong, use this order:

1. Disable residue feedback and verify the plain SAR code sequence.
2. Enable residue feedback and check that frame 1 still matches plain SAR.
3. Check that `logic1/11` drives the reserved phase.
4. Check that `Vcla` is zero before the first reserved window.
5. Check that `VB` does not move during reserved phases while `Vcla`
   updates.
6. Check the per-frame residue sequence before interpreting the FFT.
7. Extract FFT codes from the end of each frame, not from first `done`.

That order separates base SAR bugs from residue-path bugs.
