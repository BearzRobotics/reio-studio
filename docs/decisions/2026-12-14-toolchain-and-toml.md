# 2026-12-14 Toolchain and TOML library

Status: accepted by the owner (instruction to use Zig 0.17.1 and toml-zig releases).

- **Zig 0.17.1**, found on `PATH` via zvm (`~/.zvm/bin`). Other zvm versions exist locally; none are targeted.
- **toml-zig v0.4.0** for application configuration (SPECS section 6.1). It has no
  dependencies and reads from `std.Io.Reader`. Pinned by release tarball and hash, not a local path.
- **Licence consequence:** toml-zig is `LGPL-2.1-or-later WITH Simple-Library-Usage-exception`
  (v0.4.0; earlier releases were MIT). Linking is allowed under any terms provided the program
  prominently states it uses toml-zig and shows its copyright notice. RE_iO Studio must carry that notice.
  The application's own licence is still an open owner decision.
- **Alternative rejected:** a hand-written config parser; more code to test with no benefit.
