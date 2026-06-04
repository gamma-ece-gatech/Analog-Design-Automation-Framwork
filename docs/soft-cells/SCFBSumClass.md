# `SCFBSumClass`

## What It Is

`SCFBSumClass` is an event-driven switched-capacitor feedback shell for
sample-and-hold amplifier, SC summing amplifier, and SC integrator
experiments.

It models:

- `phi1` sampling of one or more inputs onto `Cs`
- `phi2` charge transfer into `Cf`
- optional `non_delayed` operation where `phi1` resets `Cs` and the live
  input is applied during `phi2`
- an OTA-enforced virtual node during `phi2`
- optional `Cf` reset in `phi1`
- explicit `CL` plus optional downstream sampled-cap loading
- output loading disconnected/reset during `phi1` and reconnected in `phi2`
- optional slew-aware settling during `phi2`
- selectable `top_plate` or `bottom_plate` sampling topology
- optional reuse of a prebuilt OTA object for future explicit netlisting

The first version is behavioral only and uses ideal OTA closure during the
transfer phase.
It now supports both phase-end event prediction and an analytical waveform
view of the `phi2` settling trajectory.

## Signal Picture

```mermaid
flowchart LR
    A["Vin vector"] --> B["Sample on Cs array in phi1"]
    B --> C["SCFBSumClass"]
    D["Cf, CL, OTA closure in phi2"] --> C
    C --> E["Vout"]
```

## Constructor

```matlab
scfb = SCFBSumClass(name, ota_spec, Cs, Cf, CL, phi1, phi2, vcm, reset_feedback_each_phi1, mymodel, "waveform", "tf", input_signs, "bottom_plate", "non_delayed");
```

## When To Use It

- You want a compact sample-and-hold amplifier shell.
- You want a compact SC summing amplifier with capacitor-weighted inputs.
- You want a resettable SC gain stage in `phi2`.
- You want the output to appear in the same `phi2` window as the live
  input rather than from a previously sampled `phi1` value.
- You want an integrator-like variant by retaining `Cf` across cycles.

## Core Behavior

With ideal OTA closure, the shell uses capacitor-weighted sampled input
charge:

```text
q_in = sum_i sign_i * Cs_i * (Vin_i - Vcm)
```

Reset mode:

```text
Vout[k] = Vcm + s * q_in / den
```

Retain mode:

```text
Vout[k] = Vcm + (Cf*(Vout[k-1] - Vcm) + s*q_in) / den
```

with:

```text
den = Cf + (sum(Cs) + Cf + Cpar_in) / A0
s = -1 for top-plate sampling, +1 for bottom-plate sampling
```

So `reset_feedback_each_phi1 = true` behaves like a sample-and-hold or
residue amplifier, while `false` behaves like a basic SC integrator.

In retain mode with `CL > 0`, the event model now inserts a passive
reconnect step before the OTA settling step:

```text
Vopen = Vcm + (Vout[k-1] - Vcm) + s*q_in/Cf          (retain mode)
Cseries = Cf * sum(Cs) / (Cf + sum(Cs))
Vreconnect = Vcm + (Cseries / (Cseries + CL)) * (Vopen - Vcm)
```

The finite-settling predictor then moves from `Vreconnect` toward the
finite-`A0` target instead of starting directly from the prior cycle’s
output. In the current event-mode Simulink block, delayed-path updates are
published at the rising edge of the transfer phase so downstream blocks
can use the new state within that same phase.

## Operation Mode

`operation_mode` accepts either:

- one scalar mode applied to every `Cs`
- one mode per `Cs` entry, using a string vector the same length as `Cs`

Examples:

```matlab
"delayed"
["delayed" "non_delayed" "delayed"]
"extra_delayed"
```

The per-cap entries accept:

- `"delayed"` for the original sampled-data shell:
  - `phi1` samples input on `Cs`
  - `phi2` settles from that stored sample toward the OTA-closed result
- `"non_delayed"` for the new live-input shell:
  - `phi1` resets `Cs`
  - `phi2` connects the live input to the OTA/Cf loop
  - the output evolves continuously during `phi2`
  - any retained `Cf` residue still contributes if
    `reset_feedback_each_phi1 = false`
- `"extra_delayed"` for a one-more-cycle delayed sampled path:
  - `phi1[k]` samples input on `Cs`
  - that sampled value is intentionally held through the next transfer
    opportunity
  - `phi2[k+1]` settles from that stored prior-cycle sample toward the
    OTA-closed result

For constant input over the cycle, the timing interpretation differs across
the modes, and the polarity now differs as well:

- delayed inputs follow the selected sampling-topology polarity
- non-delayed inputs are inherently inverting, independent of
  `sampling_topology`
- extra-delayed inputs follow the selected sampling-topology polarity, but
  use the previous cycle's sampled value at transfer time

The main additional difference is the availability of a continuous
within-`phi2` output trajectory in `non_delayed` mode.

With a mixed per-`Cs` declaration, `SCFBSumClass` combines both behaviors
in the same shell:

- delayed capacitors contribute stored `phi1` charge
- non-delayed capacitors are reset in `phi1` and contribute live `phi2`
  charge
- extra-delayed capacitors contribute a stored sample from the previous
  cycle

`CL` in this shell should be interpreted as the effective output load seen
during `phi2`. That load can come from:

- an explicit standalone load capacitor
- the sampling capacitance of the next stage
- the sum of both

The class therefore exposes a separate downstream sampled-load term and
uses `CL_effective = CL + downstream_sampling_load` for output-loading
effects.

If `include_slew_effects` is enabled, the class also supports a two-piece
`phi2` settling model:

- estimate the initial OTA-input jump from the `Cs`-`Cf`-`CL_effective`
  capacitive network
- compare that jump against a slew boundary, typically `2*ID/gm`
- if the jump exceeds that boundary, move the output at the slew-rate
  first, while the OTA input collapses at `beta * SR`
- when the input error falls back below the slew boundary, finish the
  remaining `phi2` interval with the usual small-signal settling model

For detailed settling inspection, the class now exposes:

- `predict_phi2_waveform(vin_sampled, vout_prev, num_points)`
- `predict_cycle_waveform(vin_sampled, vout_prev, num_points_per_phase)`
- `predict_phi2_output_at_time(vin_phase, vout_prev, t_elapsed)`
- `get_phi2_loopgain_frequency_response(freq_hz)`
- `get_phi2_phase_margin()`
- `report_phi2_loopgain(freq_hz)`

These return piecewise closed-form waveforms as structs with fields such as
`t`, `vout`, `vin_error`, `vstart`, `vtarget`, `t_slew`, and `tau_small_signal`.
The small-signal portion is represented as a single exponential chosen to
match the shell's phase-end settling fraction over the available `phi2`
time.

For small-signal loop-stability review, the shell now also exposes the
`phi2` OTA loop directly:

- `get_phi2_loopgain_frequency_response(...)` returns a struct with
  `freq_hz`, `loop_response`, `magnitude_db`, and unwrapped `phase_deg`
- `get_phi2_phase_margin()` returns `beta`, DC loop gain, gain margin, and
  phase margin summary fields
- `report_phi2_loopgain(...)` prints a compact summary and returns both the
  summary struct and the sampled frequency response

`predict_phi2_output_at_time(...)` is especially useful with
`operation_mode = "non_delayed"` when you want the continuous output value
partway through `phi2`.

For mixed-mode shells, you can also pass a struct with explicit delayed and
live inputs:

```matlab
vin_spec = struct("phi1_sampled", [0.2 0.0], "phi2_live", [0.2 0.35]);
```

Delayed `Cs` entries use `phi1_sampled`; non-delayed entries use
`phi2_live`.

If `extra_delayed` entries are present and you want the analytical helper
functions to reflect the one-cycle offset explicitly, pass:

```matlab
vin_spec = struct( ...
    "phi1_sampled", [0.2 0.0 0.4], ...
    "phi1_sampled_prev", [0.1 0.0 0.3], ...
    "phi2_live", [0.2 0.35 0.4]);
```

Extra-delayed `Cs` entries use `phi1_sampled_prev`.

## Sampling Topology

`sampling_topology` accepts:

- `"top_plate"` for the original behavior
- `"bottom_plate"` for the complementary bottom-plate-sampling declaration

In the current event-driven model, the key topology-dependent difference is
the sampled-data gain polarity for delayed inputs:

- `"top_plate"` gives inverting gain
- `"bottom_plate"` gives noninverting gain

For `non_delayed` inputs, the live transfer path is modeled as inherently
inverting regardless of topology choice.

The model still does not include explicit bottom-plate parasitics,
charge injection, or feedthrough, so those nonideal differences are not
yet represented.

## Netlisting Intent

`SCFBSumClass` now keeps two OTA notions separate:

- a behavioral OTA specification for sampled-data prediction
- an optional prebuilt OTA implementation handle for future explicit
  netlisting

The intended future flow is:

- behavioral simulation uses the OTA abstraction
- explicit switched-cap netlisting reuses the attached prebuilt OTA object
  when present
- if explicit netlisting is requested without a prebuilt OTA attached, the
  class stops with a clear error and asks for an OTA implementation first

Helpful API points:

- `set_ota_behavioral_spec(...)`
- `set_ota_implementation(...)`
- `has_prebuilt_ota()`
- `assert_netlist_implementation_ready()`
- `should_use_prebuilt_ota_for_netlisting()`
- `export_netlist_implementation_spec()`

## Watch Out For

- The class is still behavioral; waveform mode is an analytical prediction,
  not a transistor-level transient simulation.
- The reconnect droop uses a compact `Cs`-`Cf` series-sharing model and
  does not include switch resistance, feedthrough, or charge injection.
- For settling, downstream sampled loading is folded into the effective
  OTA load when the OTA abstraction comes from `IdealGmClass` or an
  `SCOTAEquivalent` derived from it.
- Slew-aware settling is opt-in and currently depends on OTA chart fields
  such as `gm`, `ID`, `Iout`, `slew_rate`, or `slew_boundary`.
- `SCFBSumClass` is behavioral only and does not netlist.
- In event mode, delayed paths publish their phase-end value at the
  transfer-phase rising edge. In waveform mode, delayed and non-delayed
  paths expose a continuous within-transfer-phase exponential response.
  That response uses an equivalent small-signal time constant and remains
  a compact behavioral approximation of the closed-loop settling.
