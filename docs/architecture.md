# Architecture (planned; no code exists yet)

Everything below is the SPECS section 4 design plus milestone 0 findings, not implemented behaviour.

```text
 local CSV + fonts (user-supplied)     reviewed supplemental data
            |                                   |
            +------- import / validate ---------+
                            |
                      core (no GTK)
                    /       |       \
                  cli    project    ui (GTK4)
                                      |
                              system GTK theme
```

Arrows are data flow. `core` owns immutable, indexed datasets; `ui` borrows read-only views.
Modules: core, import, project, ui, theme, audio, cli, in one repository.

Milestone 0 constraints: core and import are testable headless against `test/fixtures/synthetic/`.
Import is transactional: any row error rejects the whole file with row/field diagnostics.
