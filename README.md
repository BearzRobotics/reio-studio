# RE_iO Studio

A desktop program (Zig, GTK4) to explore, compare and transcribe the sounds of the RE_iO script. Pre-alpha: only a headless core importer exists. See `ai/SPECS.md` for the specification and `docs/` for current status.

## License

Copyright (c) 2026 Dakota James Owen Keeler.

- **The programs** (GUI, CLI, everything outside `src/core/`) are free software under the GNU General Public License, version 2 or (at your option) any later version (`GPL-2.0-or-later`, text in `LICENSE`), the same as DKDE.
- **The core library** (the `reio_core` module, `src/core/`) is under `LGPL-2.1-or-later WITH Simple-Library-Usage-exception` (`LICENSE.LGPL`), following util-core, so a program built with it need not be under the GPL. It must stay free of GTK.
- Each source file names its license in its first line.
- The bundled RE_iO Script data and fonts (`data/reio-script/`) are the designer's work, under the MIT License (`data/reio-script/LICENSE`); the phonetic classification they are based on is Luciano Canepari's. See `data/reio-script/PROVENANCE.md`.
- Dependencies keep their own licenses (toml-zig: LGPL-2.1-or-later with the Simple Library Usage exception; its notice must be shown by programs that use it).

The program copyright line follows the owner's other projects and is not yet confirmed.
