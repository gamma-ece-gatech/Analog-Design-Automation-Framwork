# `SCMdacClass`

## What It Is

`SCMdacClass` is an event-driven switched-capacitor MDAC / residue-amplifier
shell for pipelined ADC stage exploration.

It models:

- `phi1` bottom-plate sampling of `Vin` onto a capacitor array
- `phi2` code-dependent top-plate switching to `VrefP` / `VrefN`
- charge transfer into `Cf` around an OTA virtual node
- finite OTA DC gain error
- finite `phi2` settling error
- optional reuse of a prebuilt OTA object for future explicit netlisting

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
mdac = SCMdacClass(name, ota_spec, sample_caps, Cf, CL, phi1, phi2, vrefp, vrefn, vcm, Cpar_in, initial_sampled_input, mymodel, "event", "tf");
```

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

where each `VDAC_i` is decoded from the digital code onto `VrefP` or
`VrefN`.

The finite-DC-gain target during `phi2` is:

```text
Vout_target = Vcm + q_residue / den
q_residue = sum(Cs) * (Vin - Vcm) - sum_i Cs_i * (VDAC_i - Vcm)
den = Cf + (sum(Cs) + Cf + Cpar_in) / A0
```

The actual end-of-phase residue then moves only partway to that target
according to the selected settling model.

## Watch Out For

- The current version is event-driven only.
- The current code path assumes bottom-plate sampling by default.
- The DAC action is idealized as direct reference switching during `phi2`.
- Comparator/sub-ADC behavior is not included here.
- `SCMdacClass` is behavioral only and does not netlist.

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
