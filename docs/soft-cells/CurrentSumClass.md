# `CurrentSumClass`

## What It Is

`CurrentSumClass` adds or subtracts current inputs at a summing node.
It is the simplest way to model current-domain loop summation in this framework.

## Signal Picture

```mermaid
flowchart LR
    A["Input Current"] --> C["CurrentSumClass"]
    B["Feedback Current"] --> C
    C --> D["Summed Current"]
```

## When To Use It

- You want to combine an input current and feedback current.
- You are building a current-domain loop such as a CT delta-sigma front end.

## Constructor

```matlab
sum1 = CurrentSumClass("sum1", Rsum, 0, 1, mymodel);
```

## Typical Example

```matlab
sum1 = CurrentSumClass("sum1", 100, 0, 1, mymodel);
series_route(sine1, 1, sum1, 1, mymodel);
series_route(rdac, 1, sum1, 2, mymodel);
```

## Transfer Function

`CurrentSumClass` is a two-input current combiner:

```text
y(s) = Ai1 * i1(s) + Ai2 * i2(s)
```

If output loading creates a pole, the loaded form becomes:

```text
y(s) = (Ai1 * i1(s) + Ai2 * i2(s)) / (1 + s/omega_p)
omega_p = 1 / (Rout * Cout)
```

As virtual-ground loading is resolved, the arm gains are re-scaled from
the effective output resistance seen at the summing node.

## Good Match

- Loop-filter summation
- Current feedback structures

## See It In A Sample Flow

- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m)

## Watch Out For

- This is a current-domain block, not a general voltage summer.
