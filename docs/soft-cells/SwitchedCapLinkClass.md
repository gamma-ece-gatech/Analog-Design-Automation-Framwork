# `SwitchedCapLinkClass`

## What It Is

`SwitchedCapLinkClass` is the event-driven capacitor-to-capacitor sharing
link in the current option-2 switched-capacitor structure.

It does not own capacitor state.

## Signal Picture

```mermaid
flowchart LR
    A["Cap 1 previous state"] --> C["SwitchedCapLinkClass"]
    B["Cap 2 previous state"] --> C
    D["ClockPhaseClass"] --> C
    C --> E["Cap 1 next candidate"]
    C --> F["Cap 2 next candidate"]
```

## When To Use It

- Two sampled capacitors connect during a phase.
- You want charge sharing or redistribution behavior.

## Constructor

```matlab
link12 = SwitchedCapLinkClass("link12", phi2, Ron_share, mymodel, "event");
```

## Typical Example

```matlab
link12 = SwitchedCapLinkClass("link12", phi2, 10e3, mymodel, "event");
link12.configure_from_cells(cap1, cap2);
```

## API Functions

Common functions you are likely to call after construction:

```matlab
link12.configure_from_cells(cap1, cap2)
Ts = link12.get_sample_time();
tshare = link12.get_share_time();
timing = link12.export_clock_timing();
tau = link12.get_equalization_tau(cap1, cap2);
[V1_next, V2_next, alpha_share, Vavg] = link12.predict_share(cap1, V1_start, cap2, V2_start);
```

What they are for:

- `configure_from_cells(...)`: copy capacitor values from two `SampleCapClass` objects into the sharing link.
- `get_sample_time()`, `get_share_time()`, and `export_clock_timing()`: expose the active share-phase timing.
- `get_equalization_tau(...)`: compute the charge-sharing equalization time constant.
- `predict_share(...)`: predict the next capacitor voltages after finite-time sharing.

## Behavioral Idea

The current implementation uses:

- capacitor-weighted charge conservation for the final average
- finite equalization over the enabled share window

In the fully settled limit:

```text
Vfinal = (C1 * V1 + C2 * V2) / (C1 + C2)
```

## Good Match

- Back-to-back T/H experiments
- Sample/sample/share experiments
- Capacitor redistribution studies

## See It In A Sample Flow

- [SC_two_th_option2_sample_script.m](../../examples/switched-capacitor/SC_two_th_option2_sample_script.m)
- [SC_phi1_dual_sample_phi2_share_sample_script.m](../../examples/switched-capacitor/SC_phi1_dual_sample_phi2_share_sample_script.m)

## Watch Out For

- This is a candidate-value predictor, not a waveform-level switch network.
- It currently focuses on two-capacitor sharing and does not yet include parasitic-aware bottom-plate or OTA-assisted behavior.
