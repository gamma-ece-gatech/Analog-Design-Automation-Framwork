# `SCFBSumClass`

## What It Is

`SCFBSumClass` is an event-driven switched-capacitor feedback shell for
sample-and-hold amplifier, SC summing amplifier, and SC integrator
experiments.

It models:

- `phi1` sampling of one or more inputs onto `Cs`
- `phi2` charge transfer into `Cf`
- an OTA-enforced virtual node during `phi2`
- optional `Cf` reset in `phi1`
- selectable `top_plate` or `bottom_plate` sampling topology

The first version is behavioral only and uses ideal OTA closure during the
transfer phase.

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
scfb = SCFBSumClass(name, ota_spec, Cs, Cf, CL, phi1, phi2, vcm, reset_feedback_each_phi1, mymodel, "event", "tf", input_signs, "bottom_plate");
```

## When To Use It

- You want a compact sample-and-hold amplifier shell.
- You want a compact SC summing amplifier with capacitor-weighted inputs.
- You want a resettable SC gain stage in `phi2`.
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

## Sampling Topology

`sampling_topology` accepts:

- `"top_plate"` for the original behavior
- `"bottom_plate"` for the complementary bottom-plate-sampling declaration

In the current event-driven model, the key topology-dependent difference is
the sampled-data gain polarity:

- `"top_plate"` gives inverting gain
- `"bottom_plate"` gives noninverting gain

The model still does not include explicit bottom-plate parasitics,
charge injection, or feedthrough, so those nonideal differences are not
yet represented.

## Watch Out For

- The current version is event-driven only.
- The OTA is idealized during `phi2`; finite settling is not modeled yet.
- `SCFBSumClass` is behavioral only and does not netlist.
- The current Simulink block updates on phase edges rather than showing
  full within-phase analog waveforms.
