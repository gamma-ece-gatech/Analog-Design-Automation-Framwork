# Development Log

This page records the major changes made in the local git repository since
the repository was created.

Scope notes:

- this log is based on local git history through `2026-05-12`
- it focuses on major project changes, not every intermediate commit
- merge commits are generally omitted unless they mark a visible milestone

## Timeline Summary

### 2025-05-13: Initial local repository

The local repository was created on `2025-05-13` with the initial
soft-cell framework:

- MATLAB class-based soft cells
- gm/ID sizing helpers
- netlist generation and OCEAN extraction helpers
- routing and assembly utilities

This is the baseline commit:

- `a340646` on `2025-05-13`: `Initial commit`

### 2025-06 to 2025-09: Early architecture expansion and refactoring

Between `2025-06-19` and `2025-09-08`, the framework expanded from the
initial base into a broader analog building-block library.

Main themes:

- introduction and rework of active and passive gain/integrator cells
- iterations on pass-element and mixer-related blocks
- refinement of gm/ID sizing scripts
- early restructuring of netlisting scripts into more specialized helpers

Representative commits:

- `8abd952` on `2025-06-19`: `May 2025`
- `f5ecad6` on `2025-08-21`: `LDO model update`
- `bbf45e9` on `2025-08-26`: `8/26 update`
- `08f419e` on `2025-08-29`: `8.28 update`
- `1e1deb4` on `2025-09-07`: `Last summer update`
- `31022f3` on `2025-09-08`: `9/8`

### 2025-11 to 2026-01: PDK and flow growth

Between `2025-11-04` and `2026-01-27`, the repository continued evolving
through periodic local updates.

Main themes:

- continued framework cleanup
- broader process support
- explicit `65nm` support added into the active codebase

Representative commits:

- `c7027a0` on `2025-11-04`: `October update`
- `a22a6ac` on `2026-01-01`: `12/31 commit`
- `af60fee` on `2026-01-02`: `1/1 update`
- `787157e` on `2026-01-27`: `65nm added`

### 2026-02 to 2026-04: Comparator and CT-DSM work

Between `2026-02-25` and `2026-04-16`, development shifted toward
comparator behavior, signal-flow corrections, and continuous-time
delta-sigma work.

Main themes:

- comparator AC-model fixes
- signal-flow changes for CT-DSM work
- `ClkCompClass`, `CompClass`, `RdacClass`, and related sizing/netlisting
  updates
- restructuring of current-summing and RC-summing cells

Representative commits:

- `a0f8305` on `2026-02-25`: `Before compclass to phase shift`
- `d5f3362` on `2026-03-01`: `Fixed CompClass AC model`
- `bc28020` on `2026-03-09`: `3/9`
- `c9df40c` on `2026-04-06`: `Modified CT-DSM signal flow`
- `c092ed8` on `2026-04-08`: `First version CT-MODs`
- `86e79e2` on `2026-04-14`: `4/14`
- `f55c9fd` on `2026-04-16`: `4/16`

### 2026-04-21 to 2026-05-03: Active top-level examples

Between `2026-04-21` and `2026-05-03`, the repository gained the main
worked examples that are now the clearest active entry points.

Main themes:

- continuous-time delta-sigma sample script
- two-stage amplifier sample script
- analog filter sample script
- cleanup and stabilization around those active flows

Representative commits:

- `eea92c4` on `2026-04-21`: `ct-mod1 sample`
- `559efd7` on `2026-04-22`: `amplifier sample`
- `cea8d25` on `2026-04-29`: `analog filter example update`
- `ed8154e` on `2026-05-03`: `5/3 update`

### 2026-05-07 to 2026-05-10: Documentation and onboarding push

Between `2026-05-07` and `2026-05-10`, the project gained a substantial
documentation layer aimed at usability and onboarding.

Main themes:

- architecture overview
- soft-cell catalog
- one-page soft-cell docs
- workflow guides

### 2026-05-12: Sketch-first flow and project naming

The framework gained an optional sketch-first path and a dedicated project
name: `GAMMA-Flow`.

Main themes:

- Simulink sketch import into MATLAB script scaffolds
- validated flat and hierarchical OTA sketch-first examples
- optional push-back sync from resolved script objects into the original sketch
- documentation updates positioning the project as `GAMMA-Flow`
- entry-point guidance
- repository README

Representative commits:

- `5344bd1` on `2026-05-07`: `docs: add beginner soft-cell catalog`
- `73252a4` on `2026-05-07`: `docs: add soft-cell one-pagers and sample links`
- `3d6040b` on `2026-05-09`: `Add workflow and entry-point documentation`
- `a429f10` on `2026-05-09`: `Add initial project documentation`
- `d7c09af` on `2026-05-10`: `Add repository README`

### 2026-05-10 to 2026-05-11: Hierarchy, SPICE export, and config layer

The most recent development phase focused on making the active flow more
structured and portable.

Main themes:

- hierarchical soft-cell container experiment
- Spectre-to-SPICE export helpers
- explicit project config layer for environment and default PDK selection

Representative commits:

- `f6ab31c` on `2026-05-10`: `Add hierarchical soft-cell container experiment`
- `710db9c` on `2026-05-11`: `Add SPICE netlist export helpers`
- `ce9ba21` on `2026-05-11`: `Add SPICE export to hierarchy experiment`
- `96d2ca3` on `2026-05-11`: `Add project config layer for PDK and environment setup`

### 2026-05-11: Sketch-first import mode

The next workflow-oriented step added an optional sketch-first entry path.

Main themes:

- Simulink sketch import helpers
- sketch-to-script scaffold generation
- explicit documentation that this mode augments, rather than replaces,
  the existing script-first flow

### 2026-05-14: Interstage loading convention clarified

The working tree now documents an explicit soft-cell modeling convention
for interstage loading:

- voltage-node loading effects should be modeled in the upstream block
- current-type loading effects should be modeled in the downstream block

This gives the routing and behavioral-model layers a clearer rule for
deciding where gain, attenuation, and current-splitting effects belong.

### 2026-05-18: RC feedback shell experiment added

The working tree now includes a dedicated behavioral reduction experiment
for RC feedback wrapped around a voltage-gain chain.

Main themes:

- detect `RCnetSumFBClass` plus downstream `AvClass` feedback motifs in a routed model
- collapse that loop into a new `RCFBVoltageGainShellClass`
- approximate the loop with a Miller-based RC input transfer function,
  chain DC gain, and a second pole at the detected chain GBW
- keep the shell input unloaded and the shell output idealized for now

## Milestone Table

| Date | Commit | Milestone |
| --- | --- | --- |
| `2025-05-13` | `a340646` | initial local repository and base soft-cell/netlisting framework |
| `2025-08-21` | `f5ecad6` | major LDO-related and active/passive cell update |
| `2025-09-07` | `1e1deb4` | netlisting helpers reorganized into specialized script folders |
| `2026-01-27` | `787157e` | `65nm` support added |
| `2026-03-01` | `d5f3362` | comparator AC-model fix |
| `2026-04-06` | `c9df40c` | CT-DSM signal-flow modification |
| `2026-04-08` | `c092ed8` | first CT-MOD flow landed |
| `2026-04-21` | `eea92c4` | CT-MOD1 sample script added |
| `2026-04-22` | `559efd7` | two-stage amplifier sample script added |
| `2026-04-29` | `cea8d25` | analog filter sample script added |
| `2026-05-07` | `5344bd1` | architecture and soft-cell onboarding docs added |
| `2026-05-09` | `3d6040b` | workflow and entry-point documentation added |
| `2026-05-10` | `f6ab31c` | hierarchical soft-cell container experiment added |
| `2026-05-11` | `710db9c` | SPICE export helpers added |
| `2026-05-11` | `96d2ca3` | project config layer and explicit PDK/environment setup added |
| `2026-05-11` | `working tree` | sketch-first Simulink import mode added |
| `2026-05-14` | `working tree` | interstage loading convention documented |
| `2026-05-18` | `working tree` | RC feedback shell experiment and wrapper class added |

## How To Maintain This Log

For future updates, prefer adding entries when one of these happens:

- a new active workflow becomes the recommended entry point
- a new architecture layer or major subsystem is introduced
- a major refactor changes how users should understand the codebase
- documentation or environment handling changes onboarding materially

If a future change is small or highly local, it usually does not need a new
development-log milestone entry.
