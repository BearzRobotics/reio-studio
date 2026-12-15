# 2026-12-14 DKDE theme interface findings

Source inspected: `/stuff/git/dkde/docs/theming.md` at commit `34af68be01c2d2db68ebd258bba48329f31d012c`.

- DKDE settings are in `~/.config/dkde/dkde.toml`, group `[appearance]`: `dark`, `accent`, `font`, `icon-theme`, `ui-icon-theme`, `export-toolkits`.
- With `export-toolkits = true`, DKDE writes `gtk-4.0/settings.ini` and `gtk-4.0/gtk.css` (and GTK3/Qt files) under `~/.config`. A plain GTK4 program inheriting the system theme therefore follows DKDE with no DKDE-specific code.
- DKDE's stylesheet, `@dkde_*` colour variables and `~/.config/dkde/style.css` apply to DKDE's own programs only; the doc names no stable interface for third-party apps.
- DKDE's own bug notes (`docs/bugs/06-common-calendar.md`) say these exported files are overwritten. RE_iO Studio must never write them.

Decision: milestone 1 follows the GTK system theme only (no DKDE parsing); the adapter in SPECS 6.1 is deferred until DKDE documents a stable interface. Reading `dkde.toml` is optional and not yet approved.
Untested: live switching in a DKDE session.

## Answer from the DKDE session (2026-12-14, relayed by a peer Claude session, not a documented guarantee)

1. The supported interface for third-party GTK4 apps is the export (`~/.config/gtk-4.0/settings.ini` and `gtk.css`). Reading `dkde.toml` or loading DKDE's `style.css` is for DKDE's own apps and ties an app to internals.
2. `@dkde_*` variables are not promised as public API; they exist only where DKDE's stylesheet is loaded. Use fallbacks if used at all.
3. Following `gtk-application-prefer-dark-theme` (GtkSettings `notify::` signal) is enough for live dark/light switching.
4. Caveat: the export exists only when `export-toolkits=true`; do not assume it.

**Decision (supersedes the milestone 1 note above):** use only GTK's system theme and GtkSettings notifications. No DKDE parsing, no `@dkde_*` use. Document that DKDE users need `export-toolkits = true`.
