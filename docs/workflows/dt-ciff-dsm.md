# DT CIFF DSM Workflow

This guide documents
[DTDSM_2nd_order_CIFF_sample_script.m](../../examples/switched-capacitor/DTDSM_2nd_order_CIFF_sample_script.m).

Use it when you want a runnable second-order discrete-time delta-sigma
modulator example built from the current switched-capacitor soft-cell
library.

## What The Script Builds

The script creates a second-order CIFF DT-DSM using:

- `SCMdacClass` for the first integrator and DAC feedback path
- `SCFBSumClass` for the second integrator
- `SCFBSumClass` for the CIFF feedforward summer
- `IdealQuantizerClass` for the 4-bit clocked quantizer
- `ClockPhaseClass` objects for the nonoverlapping `phi1` and `phi2`
  timing

The generated Simulink model is:

- [DTDSM_2nd_order_CIFF_sample.slx](../../DTDSM_2nd_order_CIFF_sample.slx)

## Loop Timing

The model uses two nonoverlapping phases:

- `phi1`: quantizer sample phase and second-integrator transfer phase
- `phi2`: first-integrator transfer phase and second-integrator sample
  phase

The loop blocks use event-mode switched-capacitor semantics. Delayed-path
blocks publish their settled event value at the rising edge of the transfer
phase so downstream live paths can consume the updated value in the same
phase.

The current stage timing is:

- integrator 1 samples `Vin` on `phi1` and transfers on `phi2`
- integrator 1 uses a non-reset `Cf`
- integrator 1 uses a 4-bit binary-weighted `SCMdacClass` capacitor array
  so the full quantizer feedback code is represented
- integrator 2 samples integrator-1 output on `phi2` and transfers on
  `phi1`
- integrator 2 uses a non-reset `Cf`
- the CIFF summer samples integrator-1 output on `phi2`
- the CIFF summer passes integrator-2 output live during `phi1`
- the quantizer triggers at the falling edge of `phi1`

## Sign Conventions

The CIFF summer is configured to implement:

```text
Vsum = int1 + int2
```

`SCFBSumClass` models `non_delayed` paths as inherently inverting because
the live path behaves like an inverting switched-capacitor amplifier. The
DTDSM script therefore applies an explicit second sign flip on the
integrator-2 summer branch.

In the script this is represented by:

```matlab
sum_input_signs = [1 -1];
sum_operation_modes = ["delayed" "non_delayed"];
```

## Quantizer And Feedback

The quantizer is a 4-bit unsigned ideal ADC:

- code range: `0` to `15`
- mid-code: `8`
- references: `vrefn = -0.5`, `vrefp = 0.5`
- LSB: `0.0625 V`

The script initializes both the quantizer and feedback memory at mid-code
so the zero-input operating point does not start with artificial full-scale
negative feedback.

The feedback memory is used to break the Simulink algebraic loop. The
integrator state itself is not stored in that memory block; non-reset `Cf`
state is held inside the switched-capacitor library blocks.

## Downstream Sampling Loads

The DTDSM script uses `series_route(...)` for direct analog soft-cell
connections. This automatically registers the downstream sampling load for
the direct integrator-1 to integrator-2 connection.

The CIFF summer has one vector Simulink input assembled through a `Mux`, so
its two per-cap input branches still use explicit `add_line(...)` wiring.
The script registers those two branch-specific loads explicitly.

The current load map is:

- integrator 1 sees the integrator-2 sampling capacitor
- integrator 1 also sees the delayed integrator-1 input capacitor in the
  CIFF summer
- integrator 2 sees the live non-delayed integrator-2 input capacitor in
  the CIFF summer

These contributions are added through
`set_downstream_sampling_load_contribution(...)`. Each integrator then uses:

```text
CL_effective = CL + downstream_sampling_load
```

for its OTA settling and output-loading calculations.

## Analysis Outputs

The script runs 1024 cycles with:

```matlab
fin = Fs * 11 / 1024;
```

It writes the main artifacts under:

- [dump](../../dump)

Important generated outputs include:

- `dtdsm_2nd_order_ciff_response.png`
- `dtdsm_2nd_order_ciff_sampled_output_1024.png`
- `dtdsm_2nd_order_ciff_output_fft_1024.png`

The FFT is calculated from the 1024 sampled quantizer output codes taken at
the `phi1` falling edges.

## Assumptions

This workflow assumes:

- MATLAB is available
- Simulink is available
- `analog_soft_cell_library/update_sc_soft_cell_library.m` can regenerate
  the switched-capacitor library blocks
- the model is behavioral and event-driven
- switch nonidealities, kT/C noise, charge injection, and clock feedthrough
  are not modeled
- the OTA closures use high-bandwidth `IdealGmClass` abstractions for near
  complete settling

## Recommended Reading Order

If this is your first time using the flow:

1. read [../switched-capacitor-modeling.md](../switched-capacitor-modeling.md)
2. read [../soft-cells/SCFBSumClass.md](../soft-cells/SCFBSumClass.md)
3. read [../soft-cells/SCMdacClass.md](../soft-cells/SCMdacClass.md)
4. read [../soft-cells/IdealQuantizerClass.md](../soft-cells/IdealQuantizerClass.md)
5. open [DTDSM_2nd_order_CIFF_sample_script.m](../../examples/switched-capacitor/DTDSM_2nd_order_CIFF_sample_script.m)
6. open [DTDSM_2nd_order_CIFF_sample.slx](../../DTDSM_2nd_order_CIFF_sample.slx)
