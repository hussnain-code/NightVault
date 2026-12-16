#!/bin/sh
# Development helper: assemble the given modules (default: all) and show errors.
ML="/c/Program Files/Microsoft Visual Studio/18/Community/VC/Tools/MSVC/14.52.37025/bin/Hostx64/x86/ml.exe"
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/obj
mods="$*"
[ -z "$mods" ] && mods=$(ls src/*.asm | xargs -n1 basename | sed 's/\.asm$//')
rc=0
for f in $mods; do
  out=$("$ML" -nologo -c -coff -Zi -W3 -I include -I "C:/Irvine" -Fo build/obj/$f.obj src/$f.asm 2>&1 | grep -v "Assembling\|A4011\|^ *$")
  [ -n "$out" ] && { echo "$out"; rc=1; }
done
exit $rc
