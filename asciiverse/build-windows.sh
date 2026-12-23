#!/bin/sh
# Builds UnNetHack's Windows console game on Linux, cross-compiled, into
# out-win/: unnethack.exe and its data library, nhdat. Used by
# .github/workflows/asciiverse-release.yml, one target at a time:
#
#   CC=x86_64-w64-mingw32-gcc LUA_SRC=... asciiverse/build-windows.sh
#   CC=aarch64-w64-mingw32-clang LUA_SRC=... asciiverse/build-windows.sh
#
# LUA_SRC is Lua's unpacked source (lua-5.4.x/src), built here for the
# target. The machine's own Lua for asciiverse/build.sh comes as for that
# script (LUA, LUA_INCLUDE, LUA_LIB, or the system's). Needs what
# asciiverse/build.sh needs and the cross compiler.
#
# How: nhdat holds levels compiled by UnNetHack's own lev_comp and the
# dungeon by dgn_comp, which write C structs as they are in memory; the
# game reads them back the same way. The tools run here, on Linux, where
# a long is 8 bytes; on Windows it is 4. So the build works in a copy of
# the tree in which the long fields of those files (the version header,
# an opcode's value, the opcode count) are ints: on Windows, where int
# and long are the same size, the game is unchanged by that, and the
# tools on Linux write the files as the Windows game reads them.
# asciiverse/build.sh builds the tools and nhdat in that copy; the game
# is then compiled from the same copy with the Windows port's files
# (sys/winnt, sys/share) and the tty interface, as sys/winnt/Makefile.gcc
# lists them.
set -eu
cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="$ROOT/out-win"
T="$OUT/tree"
CC="${CC:?set CC to the cross compiler}"
LUA_SRC="${LUA_SRC:?set LUA_SRC to Lua 5.4 source (its src folder)}"
AR="${AR:-$(echo "$CC" | sed 's/-\(gcc\|clang\)$/-ar/')}"
rm -rf "$OUT" && mkdir -p "$T" "$OUT/obj" "$OUT/lua"
tar --exclude=./.git --exclude=./out --exclude=./out-win --exclude=./dist --exclude=./stage -cf - . | (cd "$T" && tar -xf -)

# the longs in the data files become ints (above)
cd "$T"
sed -i 's/^\(    \)unsigned long \(incarnation\|feature_set\|entity_count\|struct_sizes\);/\1unsigned int \2;/' include/global.h
sed -i '/^struct opvar {/,/^};/s/^\(        \)long l;/\1int l;/' include/decl.h
sed -i 's/^\(    \)long n_opcodes;/\1int n_opcodes;/' include/sp_lev.h
[ "$(grep -c '^    unsigned int \(incarnation\|feature_set\|entity_count\|struct_sizes\);' include/global.h)" = 4 ] || { echo "version_info not changed" >&2; exit 1; }
[ "$(sed -n '/^struct opvar {/,/^};/p' include/decl.h | grep -c '^        int l;')" = 1 ] || { echo "opvar not changed" >&2; exit 1; }
grep -q '^    int n_opcodes;' include/sp_lev.h || { echo "sp_lev not changed" >&2; exit 1; }

# tools, nhdat and the generated headers, on this machine
CC=cc sh asciiverse/build.sh
B="$T/out/build"

# Lua for the target
for f in "$LUA_SRC"/*.c; do
  case "$(basename "$f")" in lua.c|luac.c) continue ;; esac
  $CC -c -O2 -w -DLUA_COMPAT_5_3 "$f" -o "$OUT/lua/$(basename "$f" .c).o"
done
$AR rcs "$OUT/liblua.a" "$OUT"/lua/*.o

# the game, for Windows: the Linux build's list of game files without its
# Unix, curses and tty ones and its POSIX regex, then the Windows port's,
# pattern-matching regex and the tty interface's
cd "$B/src"
# configure's answers (config.h reads them under AUTOCONF, as in the
# Linux build): the game's features stay as on Linux (the data
# was built with them, and seduction stays out), its answers about this
# machine's system go (Linux, headers, curses, /dev/urandom, POSIX regex
# for menu colours (sys/winnt/defaults.nh writes them as wildcards), its #undef
# WIN32)
grep -v -E '^#(define|undef) (HAVE_[A-Z0-9_]*|LINUX|SYSV|BSD|PACKAGE_[A-Z_]*|STDC_HEADERS|YYTEXT_POINTER|CYGWIN32|WIN32|STRNCMPI|CURSES_GRAPHICS|DEV_RANDOM|SIZEOF_[A-Z_]*|uint32_t|uint64_t|PDCURSES_[A-Z0-9_]*|MENU_COLOR_REGEX)( |$)' \
  ../include/autoconf.h > ../include/autoconf.win
mv ../include/autoconf.win ../include/autoconf.h
grep -q '^#undef SEDUCE' ../include/autoconf.h || { echo "SEDUCE not undefined" >&2; exit 1; }
printf '#include "hack.h"\n#ifdef SEDUCE\n#error SEDUCE is on\n#endif\n#ifndef WIN32\n#error not WIN32\n#endif\n' > "$OUT/check.c"
$CC -E -std=gnu17 -I../include -I../sys/winnt -I../sys/share -I"$LUA_SRC" -DAUTOCONF -DWIN32CON -DTTY_GRAPHICS -DDLB -DASCIIVERSE "$OUT/check.c" > /dev/null
CORE=$(ls *.o | sed 's/\.o$//' | grep -v -E '^(unix|ioctl|curs|getline|termcap|topl|wintty|posixregex|recover)|_util$')
SRCS=""
for c in $CORE; do SRCS="$SRCS src/$c.c"; done
SRCS="$SRCS sys/share/pcmain.c sys/share/pcsys.c sys/share/pcunix.c sys/share/nhlan.c sys/share/pmatchregex.c"
SRCS="$SRCS sys/winnt/winnt.c sys/winnt/nttty.c sys/winnt/ntsound.c"
SRCS="$SRCS win/tty/getline.c win/tty/termcap.c win/tty/topl.c win/tty/wintty.c"
for f in $SRCS; do
  o="$OUT/obj/$(basename "$f" .c).o"
  $CC -c -O2 -std=gnu17 -w -I../include -I../sys/winnt -I../sys/share -I"$LUA_SRC" \
    -DAUTOCONF -DWIN32CON -DTTY_GRAPHICS -DDLB -DASCIIVERSE "$B/$f" -o "$o" || failed="${failed:-} $f"
done
[ -z "${failed:-}" ] || { echo "did not compile:$failed" >&2; exit 1; }
$CC -s -o "$OUT/unnethack.exe" "$OUT"/obj/*.o "$OUT/liblua.a" -lwinmm
# the keyboard handlers the console port loads beside the program
# (nhdefkey.dll, and the two the altkeyhandler option can pick); without
# nhdefkey.dll it stops at start. gnu89: nhraykey.c has a parameter
# without a type, which clang no longer takes otherwise
for k in nhdefkey nh340key nhraykey; do
  $CC -shared -s -O2 -std=gnu89 -w -I../include -I../sys/winnt -I../sys/share -I"$LUA_SRC" \
    -DAUTOCONF -DWIN32CON -DTTY_GRAPHICS -DDLB -DASCIIVERSE "$B/sys/winnt/$k.c" -o "$OUT/$k.dll"
done
cp "$T/out/nhdat" "$OUT/"
ls -l "$OUT/unnethack.exe" "$OUT"/*.dll "$OUT/nhdat"
