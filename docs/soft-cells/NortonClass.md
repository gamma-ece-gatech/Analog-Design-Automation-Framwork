# `NortonClass`

## What It Is

`NortonClass` is a behavioral Thevenin-to-Norton adapter.
It takes a voltage-domain output from the preceding soft cell and exposes the same signal as a current-domain output.

## Signal Picture

```mermaid
flowchart LR
    A["Voltage Input"] --> B["NortonClass"]
    B --> C["Current Output"]
```

## When To Use It

- You have a voltage-output stage and want the next block to see a current-domain source.
- You want the upstream stage's `Rout` to become the Norton shunt resistance.
- You want the current conversion to follow `I = V / Rn`, where `Rn` is propagated from the preceding stage.

## Constructor

```matlab
n1 = NortonClass("n1", mymodel);
```

## Typical Example

```matlab
av1 = ActiveAvClass("av1", -10, 10e6, 100e-15, 0, "N", 1, mymodel);
n1 = NortonClass("n1", mymodel);
sum1 = CurrentSumClass("sum1", 100, 0, 1, mymodel);

series_route(av1, 1, n1, 1, mymodel);
series_route(n1, 1, sum1, 1, mymodel);
```

## Behavior In Series Routing

- `NortonClass` presents `Rin = inf`, so the adapter itself does not add extra voltage-node loading to the preceding stage.
- During `series_route`, the preceding stage's `Rout` is copied into `NortonClass` and used as both:
  - the Norton shunt resistance `Rn`
  - the output resistance reported to the downstream current-input block
- The voltage-to-current conversion gain becomes:
  `Gm = 1 / Rn`

## Transfer Function

The adapter law is:

```text
H(s) = gm_N = 1 / Rn
```

where `Rn` is the propagated upstream output resistance.

`NortonClass` does not add its own pole in the constructor. By framework
convention, output-side current loading is handled in the downstream
receiving block instead.

## Good Match

- Voltage-output stages that need to hand off into a current-input block
- Lightweight behavioral exploration of Thevenin/Norton transformations

## Watch Out For

- This is a behavioral adapter, not a sized transconductor like `GmClass`.
- By framework convention, voltage-node loading should be modeled in the upstream block, and current-type loading should be modeled in the downstream block.
- That means `NortonClass` itself does not absorb downstream current splitting or output-side loading into its own transfer function.
