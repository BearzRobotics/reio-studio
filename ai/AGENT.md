# RE_iO Studio — Agent engineering rules

Read `ai/SPECS.md`, `ai/DOCUMENTATION.md` and relevant implementation before work. The specification defines intended behavior; tests and source establish current behavior. Raise conflicts rather than quietly changing requirements. This file applies to all contributors and automated agents.

## Engineering priorities

Correctness, explicit resource ownership, readable design, measured efficiency and portability, in that order. Favor simple data transformations and contiguous storage when beneficial. Avoid gratuitous abstractions, duplicate state, hidden allocations and dependencies. Keep the phonetics core independent of GTK. Do not create separate repositories or adopt frameworks without a demonstrated need and owner approval.

## Workflow

1. Inspect the repository, current changes, build files and exact toolchain. Preserve unrelated user changes.
2. Identify requirements, affected interfaces, authoritative sources and risks. For consequential choices, present alternatives and obtain approval before implementing.
3. Implement a small coherent change with tests. Check actual Zig standard library and dependency source for APIs; never invent interfaces.
4. Run formatting, builds, tests and applicable GUI/manual checks. Report exact commands and results, including failures or checks not run.
5. Update documentation and help in the same change. Summarize behavior, limitations, decisions and remaining work. Do not claim completion on compilation alone.

## Zig and native resources

Use explicit allocator ownership and lifetimes. Pair allocations, file handles, GTK references, signal connections and audio resources with cleanup on every path. Use defer/errdefer where appropriate. Document borrowed versus owned values and callback lifetimes. Avoid unchecked casts and overflow; validate external data at boundaries. Prefer typed errors and actionable diagnostics over panics for user input. Do not suppress errors or use unreachable for recoverable failures. Keep shared mutable state scoped and document synchronization. Never touch GTK widgets from worker threads; marshal results and cancel work safely. Measure before optimizing; record reproducible benchmarks, not estimates presented as measurements.

## Linguistic integrity and licensing

The upstream script is provisional. Never manufacture glyph mappings, audio, examples, attestation or educational facts. Preserve original labels and provenance; mark unknowns and disputes. Do not change upstream codepoint meanings or silently normalize conflicting data. Ask the designer about script-specific ambiguity and seek appropriate phonetic sources for linguistic claims. Use synthetic fixtures clearly labeled as such. No bundling or redistribution of restricted assets without documented permission; do not assume a public repository is open source. Keep code and asset licenses separate.

## UI and integration

Use GTK4 without libadwaita; preserve conventional DKDE-like layout, accessibility and theme behavior. Do not hardcode colors, require a DKDE session, or modify desktop settings globally. Verify integration against current DKDE sources. Keep all essential operations offline. Never add telemetry, remote calls, background recording or hidden downloads. Validate imported files and avoid executing embedded content. Ask before introducing new dependencies or changing persistent formats.

## Testing and architecture

Test normal, boundary and failure paths. Use deterministic fixtures and headless core tests. Cover malformed imports, missing fonts, ambiguity, migration and data loss prevention. Verify UI behavior on actual supported sessions when available; label untested platforms. Maintain `docs/architecture.md` and decision records under `docs/decisions/` for significant choices, including alternatives and consequences. Explain non-obvious invariants and algorithms. Avoid broad refactors unrelated to the task.

## Completion checklist

- Requirements and sources checked; uncertainties disclosed.
- Ownership and failure paths reviewed; no invented APIs or linguistic data.
- Tests and build results recorded honestly; no unrelated changes.
- Manuals, help, configuration and architecture documentation updated.
- Rights and provenance preserved; no unsupported compliance or portability claims.

Reference inspiration: https://github.com/BearzRobotics/dkconsole/blob/master/ai/AGENTS.md . This project-specific adaptation does not replace upstream documentation for external APIs.
