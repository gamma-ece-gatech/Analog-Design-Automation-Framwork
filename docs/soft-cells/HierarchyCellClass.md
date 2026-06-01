# `HierarchyCellClass`

`HierarchyCellClass` is a container-only soft cell.
It does not represent one analog circuit block.
Instead, it creates a Simulink `Subsystem` so you can place a related set of soft cells inside one named hierarchy node.

## Use It When

- You want a cleaner top-level Simulink diagram for a larger system.
- You want to build a reusable front-end, feedback section, or mixed-signal stage as a visible subgroup.
- You want soft-cell objects to carry hierarchy metadata in MATLAB as well as in Simulink.

## Avoid It When

- You need the object itself to contribute gain, poles, zeros, loading, or netlisting behavior.
- You want automatic conversion of already-built top-level blocks into a subsystem.

## Constructor

```matlab
HierarchyCellClass(name, model_path, description)
```

Arguments:

- `name`: subsystem container name
- `model_path`: parent Simulink model path
- `description`: optional free-form note about what the subsystem contains

## Recommended Workflow

Create the hierarchy container first, then instantiate child soft cells inside it:

```matlab
front_end = HierarchyCellClass("front_end", mymodel, "gm plus integrator");

gm1 = GmClass("gm1", Gm_min, Av_min, BW_min, expected_CL, front_end.get_child_path());
integ1 = integIVzClass("integ1", GBW_min, DCgain_min, Pm_min, CL, front_end.get_child_path());

front_end.register_children({gm1, integ1});
```

## API Functions

Common functions you are likely to call when using hierarchy containers:

```matlab
front_end.get_child_path()
front_end.register_child(gm1)
front_end.register_children({gm1, integ1})
names = front_end.get_child_names();
front_end.configure_siso_interface(gm1, 1, integ1, 1)
front_end.mirror_external_input(src_cell, src_port)
front_end.mirror_external_output(dst_cell, dst_port)
```

What they are for:

- `get_child_path()`: returns the subsystem path to pass into child constructors.
- `register_child(...)` and `register_children(...)`: record hierarchy membership metadata.
- `get_child_names()`: inspect which children the container knows about.
- `configure_siso_interface(...)`: declare which internal input and output ports represent the container’s exposed SISO path.
- `mirror_external_input(...)` and `mirror_external_output(...)`: help route external subsystem ports to chosen child ports.

That gives you:

- a Simulink subsystem at `mymodel/front_end`
- child soft cells created inside that subsystem
- hierarchy metadata on each child such as `hierarchy_group`

## Transfer Function

`HierarchyCellClass` has no intrinsic analog transfer behavior:

```text
H(s) = 1
```

It is a container only. The child soft cells inside the subsystem carry
the real poles, zeros, gains, and loading behavior.

## Important Notes

- This class is intentionally virtual. It is not circuit-backed.
- `netlist_soft_cell_gen` skips hierarchy containers and expects you to netlist the child soft cells instead.
- `register_children` tracks hierarchy membership, but it does not automatically move an existing top-level block into the subsystem.
