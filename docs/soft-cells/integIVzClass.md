# `integIVzClass`

## What It Is

`integIVzClass` is the main current-input, voltage-output integrator used in the repository’s amplifier and loop-filter flows.
It is a core soft cell for systems where one stage hands current to the next stage.

## Signal Picture

```mermaid
flowchart LR
    A["Current Input"] --> B["integIVzClass"]
    B --> C["Integrated Voltage Output"]
```

## When To Use It

- You want the second stage of a two-stage OTA.
- You want a current-to-voltage integrator with high output impedance.

## Constructor

```matlab
integ1 = integIVzClass("integ1", K, Av2_min, fnd_min, CL, 1, mymodel);
```

## Typical Example

```matlab
integ1 = integIVzClass("integ1", 1/Cc, Av2_min, fnd_min, CL, 1, mymodel);
series_route(Gm1, 1, integ1, 1, mymodel);
```

## Transfer Function

Constructor-level model:

```text
H(s) = K / s
```

If output loading creates the non-dominant pole, the model becomes:

```text
H(s) = K / (s * (1 + s/omega_fnd))
omega_fnd = |gm| / Cout
```

So `integIVzClass` is an ideal current-to-voltage integrator at low
frequency, with one extra high-frequency pole when loaded.

## Good Match

- Two-stage amplifiers
- Current-domain loop filters
- Architectures that mainly see capacitive loading

## See It In A Sample Flow

- [Amplifier_two_stage_sample_script.m](../../Amplifier_two_stage_sample_script.m)
- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m)

## Watch Out For

- This block expects current at its input.
- If you specifically need lower output impedance, use `integIVoClass`.
