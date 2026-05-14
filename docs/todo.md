# Developer TODO

## Planned Improvements

### Add topology-enforcement support to soft-cell constructors

Current active soft-cell constructors auto-select a topology by trying candidate sizing functions in sequence and taking the first one that satisfies the design constraints.

Examples:

- `GmClass`: 5T OTA -> telescopic OTA -> folded cascode OTA
- `integIVzClass`: common-source active integrator -> cascode active integrator
- `ActiveAvClass`: common-drain buffer -> OTA-based active gain stage

This is useful for automatic exploration, but it does not currently support a user or developer forcing a specific topology during design.

### Desired behavior

Add an optional constructor argument such as `topology` or `topology_preference` so a caller can:

- force one exact topology
- optionally provide an ordered preference list
- fall back to the current automatic behavior when no topology is specified

### Suggested implementation

1. Update active soft-cell constructors to accept an optional topology selector.
2. Map allowed topology names to the corresponding sizing functions.
3. If a topology is specified, call only the matching evaluator and fail clearly if it cannot meet the requested constraints.
4. If no topology is specified, preserve the current try-in-sequence behavior.
5. Add at least one sample-script example showing both automatic selection and forced-topology selection.

### Why this matters

- supports controlled design studies
- makes comparisons between architectures easier
- improves reproducibility for experiments and future documentation
- avoids relying on evaluator ordering as an implicit design choice

### Model downstream current splitting for current-output stages

The current soft-cell framework does not yet fully model what happens when
a current-output stage such as `GmClass` drives a downstream block with a
finite input resistance such as `RmClass`.

Today, the downstream `Rin` mainly loads the upstream stage's `Rout` and
shifts pole behavior, but the chain transfer function does not explicitly
capture the resulting current splitting and loaded node-voltage
attenuation in the DC gain.

### Desired behavior

When a current-output stage drives a finite-`Rin` downstream stage, the
framework should:

- preserve the source-stage current generation model
- compute the loaded interstage node resistance seen by that current
- reflect current splitting into the downstream branch versus other shunt
  paths
- propagate the resulting node-voltage attenuation into the downstream
  stage transfer behavior

### Suggested implementation

1. Audit the `series_route(...)` path for `current -> voltage` handoff cases such as `GmClass -> RmClass`.
2. Decide whether the framework should model the interstage node explicitly or insert a behavioral adapter such as a refined `TheveninClass`.
3. Update the receiving-stage model so finite input resistance changes the effective current-to-voltage conversion seen at the port.
4. Add at least one regression example showing that changing downstream `Rin` changes the chain DC gain as expected.
5. Document which classes currently model this effect explicitly and which still approximate it through pole loading only.

### Why this matters

- avoids overstating DC gain in current-output to finite-`Rin` chains
- makes `GmClass -> RmClass` and similar handoffs physically more faithful
- clarifies when impedance loading changes only bandwidth versus when it
  should also change signal gain

### Explore MATLAB Runtime packaging for later deployment

The repository is currently organized as a MATLAB/Simulink research
framework with local environment assumptions and external tool
dependencies.

A future exploration item is to evaluate whether part of the active flow
can be packaged around MATLAB Runtime for closed-source or easier-user
distribution.

### Suggested exploration

1. Identify which active flows are compatible with MATLAB Runtime-based deployment.
2. Separate deployable MATLAB-only logic from flows that require an interactive MATLAB, Simulink, or external Cadence environment.
3. Check which MathWorks products would be required for packaging, especially MATLAB Compiler and possibly Simulink Compiler.
4. Document deployment blockers, such as unsupported toolbox usage or external runtime dependencies.
5. Decide whether the realistic target is a standalone utility, a partially deployable workflow, or just better internal packaging boundaries.

### Why this matters

- clarifies whether the framework can become easier to distribute
- supports future proprietary or internal-only packaging options
- helps separate core logic from environment-specific workflow steps
