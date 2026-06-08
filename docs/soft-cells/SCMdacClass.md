# `SCMdacClass`

## What It Is

`SCMdacClass` is an event-driven switched-capacitor MDAC / residue-amplifier
shell for pipelined ADC stage exploration.

It models:

- `phi1` bottom-plate sampling of `Vin` onto a capacitor array
- `phi2` code-dependent top-plate switching to `VrefP` / `VrefN`
- charge transfer into `Cf` around an OTA virtual node
- explicit `CL` plus optional downstream sampled-cap loading
- output loading disconnected/reset during sampling and reconnected in `phi2`
- finite OTA DC gain error
- finite `phi2` settling error
- optional slew-aware settling during `phi2`
- optional reuse of a prebuilt OTA object for future explicit netlisting
- analytical waveform prediction for `phi2` and full-cycle settling review

## Signal Picture

```mermaid
flowchart LR
    A["Vin"] --> B["Bottom-plate sample on Cs array in phi1"]
    C["Digital code"] --> D["Top-plate DAC switching in phi2"]
    B --> E["SCMdacClass"]
    D --> E
    F["Cf, CL, OTA closure"] --> E
    E --> G["Residue Vout"]
```

## Constructor

```matlab
mdac = SCMdacClass(name, ota_spec, sample_caps, Cf, CL, phi1, phi2, vrefp, vrefn, vcm, Cpar_in, initial_sampled_input, mymodel, "waveform", "tf");
```

For binary MDAC arrays, the helper includes the dummy unit-cap position at
the end:

```matlab
sample_caps = SCMdacClass.binary_weighted_caps(4, unit_cap);
% [8 4 2 1 1] * unit_cap
```

The first four entries are decoded from the digital code. The final `1C`
entry is held at `VCM`, included in `sum(Cs)`, and reported through
`get_dummy_cap_indices()`.

## When To Use It

- You want a compact pipelined-ADC residue-amplifier model.
- You want explicit MDAC capacitor weights and code-dependent DAC action.
- You want finite OTA DC gain and `phi2` settling error in one shell.

## Core Behavior

The ideal residue relation is:

```text
Vout_ideal = G * (Vin - VDAC)
G = sum(Cs) / Cf
```

with the code-dependent DAC level:

```text
VDAC = sum_i Cs_i * VDAC_i / sum(Cs)
```

where each code-controlled `VDAC_i` is decoded from the digital code onto
`VrefP` or `VrefN`; a trailing dummy cap, when present, stays at `VCM`.

The finite-DC-gain target during `phi2` is:

```text
Vout_target = Vcm + q_residue / den
q_residue = sum(Cs) * (Vin - Vcm) - sum_i Cs_i * (VDAC_i - Vcm)
den = Cf + (sum(Cs) + Cf + Cpar_in) / A0
```

The actual settled residue is predicted from the stored sample and, in the
current event-mode Simulink block, that updated state is published at the
rising edge of `phi2` so downstream blocks can use it during the same
transfer phase.

In retain mode with `CL > 0`, the event model now inserts a passive
reconnect droop before the OTA settling step:

```text
Vopen = Vcm + (Vout[k-1] - Vcm) + q_residue/Cf       (retain mode)
Cseries = Cf * sum(Cs) / (Cf + sum(Cs))
Vreconnect = Vcm + (Cseries / (Cseries + CL)) * (Vopen - Vcm)
```

So the finite-settling predictor starts from `Vreconnect` rather than the
previous held output directly.

`CL` in this shell should be interpreted as the effective phi2 output load.
That load can come from:

- an explicit standalone load capacitor
- the sampling capacitance of the next stage
- the sum of both

The class therefore exposes a separate downstream sampled-load term and
uses `CL_effective = CL + downstream_sampling_load` for output-loading
effects.

`SCMdacClass` is a voltage-input, voltage-output `SISOCellClass`, so direct
analog connections to or from the shell can use `series_route`. When an
`SCMdacClass` is the downstream block, `series_route` automatically
registers its total sampling capacitance as load on the upstream block.

If `include_slew_effects` is enabled, the class also supports a two-piece
`phi2` settling model:

- estimate the initial OTA-input jump from the switched-cap array, `Cf`,
  and `CL_effective`
- compare that jump against a slew boundary, typically `2*ID/gm`
- if the jump exceeds that boundary, move the output at the slew-rate
  first, while the OTA input collapses at `beta * SR`
- when the input error falls back below the slew boundary, finish the
  remaining `phi2` interval with the usual small-signal settling model

For detailed residue-settling inspection, the class now exposes:

- `predict_phi2_waveform(vin_sampled, code, vout_prev, num_points)`
- `predict_cycle_waveform(vin_sampled, code, vout_prev, num_points_per_phase)`
- `get_physical_cap_array()`
- `get_code_cap_count()`
- `get_dummy_cap_indices()`
- `get_phi2_loopgain_frequency_response(freq_hz)`
- `get_phi2_phase_margin()`
- `report_phi2_loopgain(freq_hz)`

These return piecewise closed-form waveform structs with fields such as
`t`, `vout`, `vin_error`, `vstart`, `vtarget`, `t_slew`, and `tau_small_signal`.
The small-signal tail is represented by a single effective exponential
chosen to match the shell's phase-end settling fraction over the available
`phi2` time.

For small-signal loop-stability review, the shell now also exposes the
`phi2` OTA loop directly:

- `get_phi2_loopgain_frequency_response(...)` returns a struct with
  `freq_hz`, `loop_response`, `magnitude_db`, and unwrapped `phase_deg`
- `get_phi2_phase_margin()` returns `beta`, DC loop gain, gain margin, and
  phase margin summary fields
- `report_phi2_loopgain(...)` prints a compact summary and returns both the
  summary struct and the sampled frequency response

## Watch Out For

- The class is still behavioral; waveform mode is an analytical prediction,
  not a transistor-level transient simulation.
- The current code path assumes bottom-plate sampling by default.
- The DAC action is idealized as direct reference switching during `phi2`.
- The reconnect droop uses a compact `Cs`-`Cf` series-sharing model and
  does not include switch resistance, feedthrough, or charge injection.
- For settling, downstream sampled loading is folded into the effective
  OTA load when the OTA abstraction comes from `IdealGmClass` or an
  `SCOTAEquivalent` derived from it.
- Slew-aware settling is opt-in and currently depends on OTA chart fields
  such as `gm`, `ID`, `Iout`, `slew_rate`, or `slew_boundary`.
- Comparator/sub-ADC behavior is not included here.
- `SCMdacClass` is behavioral only and does not netlist.
- In event mode, the Simulink block publishes its phase-end residue at the
  amplify-phase rising edge. In waveform mode, it exposes continuous
  equivalent-exponential settling throughout the amplify phase.

## Netlisting Intent

`SCMdacClass` now keeps two OTA notions separate:

- a behavioral OTA specification for sampled-data prediction
- an optional prebuilt OTA implementation handle for future explicit
  netlisting

The intended future flow is:

- behavioral simulation uses the OTA abstraction
- explicit MDAC netlisting reuses the attached prebuilt OTA object when
  present
- if explicit netlisting is requested without a prebuilt OTA attached, the
  class stops with a clear error and asks for an OTA implementation first

Helpful API points:

- `set_ota_behavioral_spec(...)`
- `set_ota_implementation(...)`
- `has_prebuilt_ota()`
- `assert_netlist_implementation_ready()`
- `should_use_prebuilt_ota_for_netlisting()`
- `export_netlist_implementation_spec()`
