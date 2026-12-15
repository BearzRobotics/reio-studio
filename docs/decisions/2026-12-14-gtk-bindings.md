# 2026-12-14 GTK bindings (PROPOSED, needs owner approval)

DKDE (`/stuff/git/dkde`, 0.3.9-rc13) imports GTK4 via the ghostty `gobject` package
(`gobject-0.3.2-Skun7LuIogBbEh-6WrLeEzMaRCnOMB3eOf__RaPYSMCZ`, `deps.files.ghostty.org`),
marked lazy, and links system `gtk4`.

| Option | For | Against |
|---|---|---|
| A. Same `gobject` package as DKDE | Matches DKDE; known to build with Zig 0.17.1 | Third-party dependency; its licence is not yet checked |
| B. `@cImport` of GTK headers | No Zig dependency | Verbose, manual ownership |

Recommendation: A, after checking the package licence and that it builds here. Not adopted until approved.
