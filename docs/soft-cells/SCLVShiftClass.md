# `SCLVShiftClass`

## What It Is

`SCLVShiftClass` is a behavioral switched-capacitor level-shift cell.

It represents a two-terminal capacitor with terminals `A` and `B`. During
`phi1`, the cell stores the voltage that should exist across the capacitor.
During `phi2`, it applies that stored voltage between the live `A` node and
the output `B` node.

## Signal Picture

```mermaid
flowchart LR
    A["VA"] --> C["SCLVShiftClass"]
    B["VA_set, optional"] --> C
    D["VB_set"] --> C
    E["phi1, phi2"] --> C
    C --> F["VB"]
```

## When To Use It

- You want a compact capacitor level shifter.
- You are modeling auto-zeroing or correlated double sampling.
- You need a behavioral noise-cancellation or offset-cancellation element.
- You want a charge-pump style level-shift primitive without device detail.

## Constructor

```matlab
lv = SCLVShiftClass("lv", Cshift, phi1, phi2, "");
```

With optional initial state and mode:

```matlab
lv = SCLVShiftClass("lv", Cshift, phi1, phi2, "", initial_delta, "event");
```

The fifth argument follows the usual soft-cell model/path slot. Pass a
model name to create the paired `analog_soft_cells/SC LV Shift` block.

## Core Behavior

In `phi1`, the stored capacitor voltage is:

```text
stored_delta = VB_set - VA_set
```

If `VA_set` is not connected or is intentionally omitted, the cell uses the
live `A` terminal value during `phi1`:

```text
stored_delta = VB_set - VA_phi1
```

In `phi2`, the output becomes:

```text
VB = VA_phi2 + stored_delta
```

So the usual connected-set relation is:

```text
VB = VA_phi2 + VB_set - VA_set
```

## Typical Example

```matlab
phi1 = ClockPhaseClass("phi1", Fs, 0.45, 0.0, 0.02);
phi2 = ClockPhaseClass("phi2", Fs, 0.45, 0.5, 0.02);

lv = SCLVShiftClass("lv", 1e-12, phi1, phi2, "");
[VB, stored_delta] = lv.predict_cycle(VA_phi1, VB_set, VA_phi2, VA_set);
```

For the unconnected `VA_set` case:

```matlab
[VB, stored_delta] = lv.predict_cycle(VA_phi1, VB_set, VA_phi2);
```

## API Functions

Common helper functions:

```matlab
lv.set_Cshift(Cshift)
lv.set_initial_delta(initial_delta)
timing = lv.export_clock_timing();
stored_delta = lv.predict_phi1_delta(VA_phi1, VB_set, VA_set);
VB = lv.predict_phi2_output(VA_phi2, stored_delta);
[VB, stored_delta] = lv.predict_cycle(VA_phi1, VB_set, VA_phi2, VA_set);
```

What they are for:

- `set_Cshift(...)`: update the modeled level-shift capacitor size.
- `set_initial_delta(...)`: set the stored voltage used before the first `phi1` event.
- `export_clock_timing(...)`: expose the linked `phi1` and `phi2` timing assumptions.
- `predict_phi1_delta(...)`: compute the stored capacitor voltage.
- `predict_phi2_output(...)`: apply a stored voltage to a live `A` value.
- `predict_cycle(...)`: run the complete phi1/phi2 event relation.

## Good Match

- Auto-zeroing
- Correlated double sampling
- Offset and low-frequency noise cancellation
- Charge-pump and flying-capacitor level-shift sketches

## See It In A Sample Flow

- [SC_lvshift_voltage_doubler_sample_script.m](../../examples/switched-capacitor/SC_lvshift_voltage_doubler_sample_script.m)

## Watch Out For

- This is currently behavioral-only and event-mode only.
- It does not model charge injection, clock feedthrough, leakage, `kT/C`
  noise, or finite switch resistance yet.
- In Simulink, connect `VA_set` to `VA` when you want the omitted
  `VA_set` behavior from the code API.
