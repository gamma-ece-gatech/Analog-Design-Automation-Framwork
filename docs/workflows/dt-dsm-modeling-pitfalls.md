# DT DSM Modeling Pitfalls

This page collects the practical issues found while bringing up the
second-order DT CIFF DSM examples. Use it as a debug checklist when a
discrete-time delta-sigma model looks stable on paper but behaves strangely
in the switched-capacitor framework.

For the runnable reference flow, see
[DT CIFF DSM Workflow](dt-ciff-dsm.md).

## Timing Pitfalls

### Confusing Physical Phase Names With Block-Local Phase Names

`SCFBSumClass` uses local `phi1` and `phi2` names:

- local `phi1`: sampling or reset phase
- local `phi2`: transfer phase

In the DT CIFF DSM, some blocks intentionally swap the physical phases when
they are constructed. The second integrator and CIFF summer sample during
physical `phi2` and transfer during physical `phi1`, so their constructors
receive:

```matlab
SCFBSumClass(..., phi2, phi1, ...)
```

Do not infer physical timing only from the variable names in the class API.
Check the constructor call and the block comment together.

### Sampling At The Wrong Edge

The quantizer triggers at the falling edge of physical `phi1`. That means:

- the CIFF summer must already have produced its physical-`phi1` transfer
  result
- the quantizer output is then available for the first integrator's
  physical-`phi2` DAC action
- code-only models should schedule quantization after the summer transfer
  and before the first-integrator transfer

If the quantizer is sampled at the wrong edge, the loop can look like it
has an unexpected extra delay or a sign error.

### Treating Delayed And Non-Delayed Paths The Same

Delayed paths use a sampled value from the previous relevant sampling
phase. Non-delayed paths use the live input during the transfer phase.

For the CIFF summer:

- the int1 feedforward path is delayed
- the int2 feedforward path is non-delayed

Mixing these up changes the loop filter. It may still run, but the apparent
NTF and phase margin will be different from the intended CIFF loop.

## Sign Pitfalls

### Forgetting The Inherent Non-Delayed Inversion

`SCFBSumClass` models the non-delayed path as inherently inverting because
that path behaves like an inverting switched-capacitor amplifier. This is
independent of the sampling topology.

To implement:

```text
Vsum = int1 + int2
```

the DTDSM example intentionally applies a second sign flip on the live int2
branch:

```matlab
sum_input_signs = [1 -1];
sum_operation_modes = ["delayed" "non_delayed"];
```

If the loop output clips or the noise shaping looks wrong, check this sign
before tuning gains.

### Assuming Bottom-Plate Sampling Fixes Every Sign

Bottom-plate sampling affects the delayed sampled-data sign convention, but
it does not remove the non-delayed inverting-amplifier sign. Treat sampling
topology and delayed/non-delayed operation as separate sign mechanisms.

## State And Delay Pitfalls

### Looking For External Memory Blocks On Integrators

Non-reset `Cf` state lives inside `SCMdacClass` and `SCFBSumClass`
persistent state or analytical state variables. There should not be a
separate Simulink `Memory` block on every integrator just to model retained
feedback charge.

The explicit memory in the Simulink DTDSM model is only for the quantizer
feedback path. It breaks algebraic-loop formation and initializes the DAC
feedback code at mid-code.

### Initializing Feedback At Code Zero

The 4-bit ideal quantizer is unsigned:

- code range: `0` to `15`
- mid-code: `8`
- `vrefn = -0.5 V`
- `vrefp = 0.5 V`

Starting the feedback path at code `0` applies a strong negative DAC value
at startup. For a zero-input bring-up, initialize the quantizer and
feedback memory at mid-code:

```matlab
quantizer_initial_code = 2^(nbits - 1);
```

### Hiding A Loop Delay In The Code-Only Scheduler

The code-only DTDSM script explicitly schedules the phases:

1. physical `phi1`: int2 transfer
2. physical `phi1`: CIFF summer transfer
3. physical `phi1` falling edge: quantizer sample
4. physical `phi2`: int1 DAC transfer using that code
5. physical `phi2`: int1 output becomes the delayed sample for the next
   cycle

Changing this order changes the loop delay. If the code-only and Simulink
outputs diverge sample-for-sample, first check this scheduler.

## Loading Pitfalls

### Forgetting Downstream Sampling Capacitance

Switched-capacitor integrators should see downstream sampling capacitors as
output load during the relevant sampling event. In the DT CIFF DSM:

- int1 sees the int2 sampling capacitor
- int1 also sees the CIFF summer delayed-path capacitor
- int2 sees the CIFF summer live-path capacitor

Direct soft-cell connections can use `series_route(...)` to register this
automatically. Mux-fed CIFF branches still need explicit per-branch load
registration:

```matlab
int1.set_downstream_sampling_load_contribution("sumff_delayed_cs", sumff.Cs(1));
int2.set_downstream_sampling_load_contribution("sumff_live_cs", sumff.Cs(2));
```

If the settling time constant looks too optimistic, print:

```matlab
int1.get_downstream_sampling_load()
int2.get_downstream_sampling_load()
```

### Assuming The Summer Has Output Loading

The current CIFF summer drives an ideal quantizer with no modeled input
capacitance. Its own output load can therefore be zero, making its internal
settling effectively instantaneous. The summer output can still move
continuously in waveform plots because its live int2 input is changing.

If quantizer input loading matters for a future study, add it explicitly
rather than assuming the ideal quantizer contributes it.

## Waveform-Mode Pitfalls

### Expecting Simulink Waveform Mode To Be A Full Switch-Level Transient

Waveform mode is behavioral. It exposes continuous within-phase settling,
but it is not a switch-level transient simulation with charge injection,
clock feedthrough, kT/C noise, or finite switch resistance.

The current Simulink waveform path uses an equivalent exponential whose
endpoint matches the selected settling result. The MATLAB analytical
helpers can evaluate the normalized closed-loop TF step profile, but the
Simulink block does not yet implement an arbitrary switched state-space TF.

### Confusing Phase-End Accuracy With Visible Settling

The DTDSM examples intentionally use high-bandwidth `IdealGmClass` OTAs for
near-complete settling. With time constants around sub-nanosecond scale, a
full 1024-cycle plot may still look edge-like.

Use the code-only transition zoom when you want to see settling shape:

```matlab
run('examples/switched-capacitor/DTDSM_2nd_order_CIFF_code_sample_script.m')
```

Look for:

- `dtdsm_2nd_order_ciff_code_settling_zoom.png`
- `dtdsm_2nd_order_ciff_code_settling_transition_zoom.png`

## Analysis Pitfalls

### Using A Non-Coherent Input Tone

For the 1024-point FFT, use a coherent tone:

```matlab
fin = Fs * 11 / 1024;
```

This avoids leakage that can masquerade as modulator instability or poor
noise shaping.

### Setting OSR Too Low During Debug

If the output spectrum looks poor, first verify the input frequency and
sample length before changing loop coefficients. Earlier debugging used:

```matlab
fin = fs / 2 / 64 / 3;
```

for a lower-bandwidth stimulus, then switched to the coherent
`Fs*11/1024` tone for the final 1024-point FFT.

### Comparing Continuous Traces Instead Of Sampled Codes

The event, waveform, and code-only flows can differ in how they display
within-phase behavior. For loop-equivalence checks, compare the quantizer
codes sampled at physical `phi1` falling edges.

The code-only scheduler is expected to match the event-mode Simulink
quantizer output sample-for-sample for the documented setup.

## Quick Debug Checklist

When the DTDSM behaves unexpectedly, check these in order:

1. quantizer range is `0` to `15`, with mid-code `8`
2. feedback memory or code state starts at mid-code
3. physical `phi1` and `phi2` are mapped correctly into block-local phases
4. the CIFF summer uses `["delayed" "non_delayed"]`
5. the non-delayed int2 summer branch has the explicit second sign flip
6. int1 downstream load is `2 pF`
7. int2 downstream load is `1 pF`
8. `fin` is coherent for FFT analysis
9. event and code-only sampled quantizer outputs still match
10. waveform plots are zoomed enough to show sub-nanosecond settling
