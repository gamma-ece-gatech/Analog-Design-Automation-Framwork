# `SCFBSumClass`

## What It Is

`SCFBSumClass` is an event-driven switched-capacitor feedback shell for
sample-and-hold amplifier and SC integrator experiments.

It models:

- `phi1` sampling of the input onto `Cs`
- `phi2` charge transfer into `Cf`
- an OTA-enforced virtual node during `phi2`
- optional `Cf` reset in `phi1`

The first version is behavioral only and uses ideal OTA closure during the
transfer phase.

## Signal Picture

```mermaid
flowchart LR
    A["Vin"] --> B["Sample on Cs in phi1"]
    B --> C["SCFBSumClass"]
    D["Cf, CL, OTA closure in phi2"] --> C
    C --> E["Vout"]
```

## Constructor

```matlab
scfb = SCFBSumClass(name, ota_spec, Cs, Cf, CL, phi1, phi2, vcm, reset_feedback_each_phi1, mymodel, "event");
```

## When To Use It

- You want a compact sample-and-hold amplifier shell.
- You want a resettable SC gain stage in `phi2`.
- You want an integrator-like variant by retaining `Cf` across cycles.

## Core Behavior

With ideal OTA closure, the shell uses:

```text
gain = -Cs / (Cf + CL)
```

Reset mode:

```text
Vout[k] = Vcm + gain * (Vin[k] - Vcm)
```

Retain mode:

```text
Vout[k] = Vout[k-1] + gain * (Vin[k] - Vcm)
```

So `reset_feedback_each_phi1 = true` behaves like a sample-and-hold or
residue amplifier, while `false` behaves like a basic SC integrator.

## Watch Out For

- The current version is event-driven only.
- The OTA is idealized during `phi2`; finite settling is not modeled yet.
- `SCFBSumClass` is behavioral only and does not netlist.
- The current Simulink block updates on phase edges rather than showing
  full within-phase analog waveforms.
