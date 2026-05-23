# `ConstSource`

## What It Is

`ConstSource` is the framework’s DC source block.
Use it whenever a node should sit at a fixed reference or bias level.

## Signal Picture

```mermaid
flowchart LR
    A["ConstSource"] --> B["Fixed Voltage or Current Level"]
    B --> C["Destination Soft Cell"]
```

## When To Use It

- You need a fixed threshold or reference.
- You want a simple bias source in a behavioral model.

## Constructor

```matlab
vref = ConstSource("vref1", VOCM, "voltage", 1, mymodel);
```

## Typical Example

```matlab
vref{i} = ConstSource(sprintf("vref%d", i), 2*i*VCM/(M + 1), "voltage", 1, mymodel);
series_route(vref{i}, 1, comp{i}, 2, mymodel);
```

## Transfer Function

For AC transfer-function assembly, `ConstSource` is modeled as:

```text
H(s) = 1
```

Its job in the transfer-function graph is to provide a fixed named source
node, not to add its own poles or zeros.

## Good Match

- Flash ADC reference ladders
- Fixed bias nodes
- Simple demonstrations

## See It In A Sample Flow

- [CTMOD1_sample_script.m](../../CTMOD1_sample_script.m) via `generate_nbit_flash`

## Watch Out For

- This is a fixed source only.
- Use `SineSource` or `PulseSource` when you need a changing input.
