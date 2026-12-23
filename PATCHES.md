# Changes from upstream

This is the Asciiverse packaging of UnNetHack, the NetHack variant by
Patric Mueller and contributors. Branch `asciiverse` is built from
upstream's `master` at `173f9faa8620844d919f2ebb14a9ab153f39e2b2`
(2026-12-02), merged on 2026-12-06, fourteen fixes after the commit
that set the version to 6.0.17 (`ab5f06395`). It started from
`c4db5abfc` (2026-10-07, 6.0.16). Upstream stopped tagging after the
6.0.4 pre-releases of 2022 and marks each release by a "Bump version
number" commit instead. The full history is here, with
github.com/UnNetHack/UnNetHack as the `upstream` remote; upstream's
commits come in by merge, and the rest is ours.

Why `master` and not 6.0.4: 6.0.16 carries four and a half years of
fixes over the last tag (418 commits, among them crash fixes such as
buying an unpaid container), and it is what upstream releases now. It
needs Lua 5.4, which 6.0.4 did not; Lua is linked in statically.

Licence: the NetHack General Public License, `dat/license` (SPDX
`NGPL`), shipped in the archive. Its section 2a asks that changed files
say so, with the date: every file we changed carries a "Changed for the
Asciiverse, 2026-10-17" notice beside the change.

Distribution packaging checked on 2026-10-17 (Repology): nixpkgs
(6.0.16; one patch, removing configure's `col` check for its macOS
sandbox), Homebrew (5.3.2 with two upstream backports, both already in
`master`), the AUR (setgid install tweaks), SlackBuilds and FreeBSD
(older versions, no source patches), Debian none. Nothing to take: the
`col` check is met by the runners and skipped in Alpine by our build
script.

## Build

- `asciiverse/build.sh` configures and builds in a copy of the tree,
  `out/build`, since UnNetHack's build writes into its source folders
  and does not build out of tree; it leaves `out/unnethack` and
  `out/nhdat`. tty and curses interfaces only (no X11, no tiles), the
  data library on, `--disable-file-areas`, `-DASCIIVERSE` for our
  changes below, `-D_GNU_SOURCE` on Linux (the curses interface includes
  `<curses.h>` before `config1.h` defines it, which Alpine's fortified
  headers do not survive). Two jobs at a time for the game, then the
  level compilers and the data library serially: their yacc steps race
  under `-j`. In Alpine, where there is no `col`, configure is told it
  exists (`HAVE_COL=yes`; it only formats the Guidebook, not built).
- `--disable-seduce`: no sex content in the Asciiverse catalog, so the
  succubus and incubus seduction scene is built out, as upstream's own
  configure option allows. A nymph still "seduces you and you start
  taking off" your armour to steal it, the classic NetHack line; left
  as it is.
- `--with-compression=no`: saved games would otherwise go through the
  `bzip2` found at build time, which a player's machine may lack.
- `asciiverse/package.sh` packs `dist/unnethack-<target>.tar.gz` from
  `asciiverse/archive/unnethack.txt` (the binary, `nhdat`, `license`);
  `.github/workflows/asciiverse-release.yml` builds static Linux in
  Alpine (x86_64, aarch64; ncurses and Lua linked in) and macOS (x86_64,
  arm64; system ncurses, Lua 5.4.8 built static in the job from lua.org,
  sha256 pinned). Upstream's own CI, `unnethack.yml`, is left as it is.
- C17, not C23: `asciiverse/build.sh` sets `ac_cv_prog_cc_c23=no`, so
  configure (autoconf 2.72) does not add `-std=gnu23` where the
  compiler's default is older (Apple clang). With `--disable-file-areas`
  `src/dlb.c` and other files keep old-style (K&R) function definitions,
  which C23 dropped; clang stops at `dlb_fopen(name, mode)` with
  "unknown type name 'name'". GCC 14 accepted them, so Linux built.
- `sys/autoconf/config.guess`, `sys/autoconf/config.sub`: GNU's
  2024-07-27 versions in place of the 2005 ones, which did not know
  aarch64 ("cannot guess build type" on the arm64 Linux runner).
- The workflow retries the Lua download from lua.org (`curl --retry 5
  --retry-all-errors --connect-timeout 20`); lua.org has refused and
  dropped connections from the macOS runners.
- `.gitignore`: `out/`, `dist/`, `stage/`.

## Source

- `src/shk.c`: `remove_ushop()`, added upstream in `173f9faa8`, is
  declared `staticfn`, a NetHack 3.7 macro UnNetHack does not have, so
  it did not compile; plain `static` here.
- Files (`sys/unix/unixmain.c`, `include/unixconf.h`, `src/files.c`):
  no setgid playground. The playground is `unnethack` under
  `$XDG_DATA_HOME` (else `~/.local/share`), made on the first run with
  its `save` folder and the empty `record`, `logfile`, `xlogfile` and
  `perm` files that the game locks by linking to them. `nhdat` and
  `license` are read from the folder the binary is in
  (`/proc/self/exe`, `_NSGetExecutablePath`, else `argv[0]`), else from
  the folder the game was started in, through the data file prefix;
  `PREFIXES_IN_USE` is turned on for that directly, since
  `NOCWD_ASSUMPTIONS`, which `decl.h` ties it to, does not build on
  Unix. `HACKDIR`, `NETHACKDIR` and `-d` still choose another
  playground. Options: without `~/.unnethackrc`, `unnethackrc` in the
  data folder is read, before upstream's `~/.nethackrc` fallback.
- Centred (`include/tcap.h`, `sys/share/ioctl.c`, `win/tty/termcap.c`,
  `win/tty/wintty.c`, `win/tty/topl.c`): on a terminal bigger than
  80x24 the tty interface keeps 80x24 and is drawn in the middle.
  `getwindowsz()` works out the offset, `cmov()` adds it to every
  absolute move, and `nocmov()`, `home()`, `tty_curs()` and the message
  line's line breaks move absolutely while there is an offset, since a
  newline, carriage return or home would land in the margin. A resize
  that only moves the screen redraws it from a cleared screen and sends
  the remembered map again (`redraw_map()`), which `docrt()` skips when
  the resize comes during its own `--More--`; the next key then shows
  everything. The curses interface, chosen with
  `OPTIONS=windowtype:curses`, lays itself out on the whole terminal as
  before.
- Saves (`include/global.h`): with no external compressor UnNetHack
  uses its own compression, and its zero-run compression (`ZEROCOMP`)
  writes saves that do not restore ("Read 0 instead of 4 bytes.",
  "Error restoring old game.", and the save is gone). With `ASCIIVERSE`
  only the run-length compression of the level map (`RLECOMP`) stays
  on. An upstream bug, to report.

## Not built

## Windows (from v6.0.17+20261202-av.2)

Windows x86-64 and ARM64 run UnNetHack's own Windows console port
(`sys/winnt`, the tty interface drawing through the console), built on
Linux with cross compilers by `asciiverse/build-windows.sh`: MinGW-w64
gcc for x86-64, llvm-mingw clang for ARM64, and Lua 5.4 from the pinned
lua.org tarball built for each. Archives are `unnethack-<target>.zip`
with `unnethack.exe` beside `nhdat` and the keyboard handlers
(`nhdefkey.dll`, `nh340key.dll`, `nhraykey.dll`, from
v6.0.17+20261202-av.3); they import only Windows' own DLLs. Not tested on Windows here (no Windows at hand); the catalog's
smoke test runs it on both.

The port's own makefile (`sys/winnt/Makefile.gcc`, run from cmd) was
tried on Windows runners on 2026-12-22 and stopped on file lists that
no longer match the source. The script does without it:

- `nhdat` is made on Linux by `asciiverse/build.sh`, whose `lev_comp` and
  `dgn_comp` write C structs as they lie in memory; the game reads them
  back the same way. A `long` is 8 bytes on Linux and 4 on Windows, so
  the script builds in a copy of the tree in which the `long` fields of
  those files are `int`: `struct version_info` (`global.h`), an opcode's
  value (`struct opvar` in `decl.h`) and the opcode count (`sp_lev.h`).
  On Windows an `int` is a `long`'s size, so the game there is unchanged
  by it (every value packed into an opcode fits in 32 bits). The sizes
  and offsets of those structs were compared for the Linux tools and both
  Windows targets (all equal), and a Linux game built from that copy was
  played on its data in wizard mode (the Oracle and the castle load).
  The quest texts are Lua, read as text.
- configure's answers are read as on Linux (`-DAUTOCONF`), so the game
  has the features `nhdat` was built with and seduction stays out
  (`--disable-seduce`; the script stops if `SEDUCE` is defined for
  Windows). Its answers about Linux itself (`LINUX`, headers, curses,
  `/dev/urandom`, its `#undef WIN32`) are dropped, and so is
  `MENU_COLOR_REGEX`: Windows has no POSIX regex, and menu colours match
  with the game's own wildcards, as `sys/winnt/defaults.nh` writes them.
- The game is compiled from that copy: the Linux build's list of game
  files without its Unix, curses and tty ones and its POSIX regex, and
  the Windows port's (`pcmain.c`, `pcsys.c`, `pcunix.c`, `nhlan.c`,
  `winnt.c`, `nttty.c`, `ntsound.c`), `pmatchregex.c` and the tty
  interface's.
- The keyboard handlers are built as DLLs from `sys/winnt`, as the
  port's makefile does (`-std=gnu89`: `nhraykey.c` has a parameter
  without a type, which clang no longer takes otherwise), and listed in
  `asciiverse/archive/unnethack.txt`; `asciiverse/package.sh` packs
  `.dll` entries for Windows only. The console port loads `nhdefkey.dll`
  at start and stops without it (exit 1), which av.2's archives did: the
  catalog's smoke test caught it on both Windows targets.

Source changes for it (marked "Changed for the Asciiverse"):

- `sys/share/pcmain.c`: the data stays beside the program and what the
  player makes (saves, bones, level and lock files, the record, the
  options file) goes to the state folder, `%LOCALAPPDATA%\unnethack`,
  through the port's file prefixes.
- `src/files.c`: the options file is `unnethackrc` in the state folder,
  as on Linux and macOS (`defaults.unh` there still works); `<share.h>`
  for the lock file's `SH_DENYRW` without `HOLD_LOCKFILE_OPEN`.
- `include/ntconf.h`: `HOLD_LOCKFILE_OPEN` and `SELF_RECOVER` left out,
  as on Unix: their code in `files.c` still treats the level files as
  `int` descriptors, which they no longer are (`NHFILE`), so it would
  hold and recover the wrong thing (clang refuses it outright).
  `<process.h>` for MinGW too (`getpid()`).
- `win/tty/wintty.c`: `tty_nh_poskey()` passed its `coordxy` (short)
  pointers to the console's `ntposkey()`, which writes `int`s, past
  them; it now goes through `int`s.
- `sys/winnt/nttty.c`: when standard input or output is not the
  console (av or another program redirected it), the console's own
  `CONIN$` and `CONOUT$` are opened instead, as the port's disabled code
  beside it would.
- `sys/share/pcsys.c`: `fopenp()`, which looks for the options file
  along `PATH` when the state folder has none (UnNetHack uses it on
  Windows, where NetHack 3.4 and SLASH'EM open the file directly), kept
  its length count across `PATH` entries and copied each entry without
  a bound: with a long `PATH`, as many Windows machines have, `strncpy()`
  wrote far past its buffer and the game crashed at its first start
  (0xC0000005). The count is now per entry and every copy stays inside
  the buffer. Found from a backtrace of a debug build run under gdb in a
  console on a GitHub Windows runner, after av.3's archives crashed in
  the catalog's smoke test (from v6.0.17+20261202-av.4).
- `sys/winnt/win32api.h`: today's Windows headers name a parameter
  `Protection` (`memoryapi.h`), which `youprop.h`'s macro of that name
  turned into an expression; the macro is set aside while they are read.

The macOS archives of this release are those of v6.0.17+20261202-av.1,
unchanged: GitHub's Mac runners were oversubscribed and the release
changes nothing on the Mac side (`macos-carry` in the workflow).

## Verification

- Run under AddressSanitizer and UndefinedBehaviorSanitizer (glibc
  build in Debian trixie): scripted games of two minutes each going
  down to the third level, fighting and picking things up, saving and
  restoring across levels, starving to death through the end-of-game
  flow (record and xlogfile written), the curses interface, the help
  menu and the licence. No reports.
- `asciiverse/record/unnethack.py` plays the preview,
  `asciiverse/casts/unnethack.cast` (100x30, asciicast v3), and with
  `--play SECONDS --bin DIR [--home DIR]` puts a build through its paces
  without recording.

## Ours

- **How to play it, at the top of README.** A short note on installing and
  starting it with av, or from a release archive; the original text follows
  unchanged.
