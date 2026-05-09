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
