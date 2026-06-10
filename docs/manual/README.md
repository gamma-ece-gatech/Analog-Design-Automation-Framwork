# GAMMA-Flow User Manual (LaTeX)

A single-PDF, human-facing user manual and tutorial for the framework,
consolidating the markdown documentation under `docs/`.

## Build

Requirements: `pandoc` and `tectonic` (`brew install pandoc tectonic`).

```sh
tools/build.sh        # regenerates appendices from markdown, then compiles main.pdf
```

The output is `main.pdf` (not tracked in git).

## Structure

- `main.tex` — book skeleton (parts, chapter includes)
- `preamble.tex` — packages, color palette, code styles, note boxes, shared TikZ styles
- `frontmatter/` — title page, about, notation/conventions
- `chapters/` — hand-written chapters:
  - Part I Getting Started: introduction, environment, two-stage OTA tutorial
  - Part II Concepts: architecture, soft-cell abstraction, SC/sampled-data modeling
  - Part III Workflows: framework workflow, sketch-first mode, netlisting
  - Part IV Case studies: Miller family, filter/CT-DSM, SC blocks, DT CIFF DSM,
    NS-SAR, debugging sampled-data models
- `figures/` — TikZ/circuitikz figures (pure `tikzpicture` files, `\input` by chapters)
- `appendix/generated/` — **auto-generated, do not edit**: produced by
  `tools/build_appendix.sh` from `docs/soft-cells/*.md` (Appendix A, soft-cell
  catalog) and `docs/soft-cell-transfer-functions.md` (Appendix B)
- `tools/` — build scripts and the pandoc lua filter

## Single source of truth

Per-cell reference content lives in the markdown one-pagers under
`docs/soft-cells/`. To fix or extend a cell page in the manual, edit the
markdown and rebuild; do not edit `appendix/generated/`.

When a new soft cell gets a one-pager, add it to the category lists in
`tools/build_appendix.sh` (same order as `docs/soft-cells/README.md`).
