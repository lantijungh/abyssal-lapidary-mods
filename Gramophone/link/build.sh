#!/bin/sh
# Builds link.dll with MinGW-w64 (on Debian or Ubuntu: apt install gcc-mingw-w64-x86-64)
set -e
cd "$(dirname "$0")"
x86_64-w64-mingw32-windres link.rc -O coff -o link.res
x86_64-w64-mingw32-gcc -std=gnu11 -Os -Wall -Wextra -Wno-unused-parameter -Wno-cast-function-type -fno-ident -fno-asynchronous-unwind-tables \
  -shared -nostdlib -s -Wl,--entry=DllMain,--dynamicbase,--nxcompat,--high-entropy-va,--no-insert-timestamp -o link.dll link.c link.res -lkernel32 -luser32 -lruntimeobject
rm link.res
