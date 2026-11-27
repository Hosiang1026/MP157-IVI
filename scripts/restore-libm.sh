#!/bin/bash
set -eux
ROOT=/home/administrator/mp157-dev
SYS=$ROOT/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
TAR=$ROOT/downloads/gcc-arm-9.2-gnueabihf.tar.xz
TMP=$(mktemp -d)
tar -xJf "$TAR" -C "$TMP" --wildcards '*/libc/lib/libm-2.30.so' '*/libc/usr/lib/libm.so' 2>/dev/null \
  || tar -xJf "$TAR" -C "$TMP" --wildcards '*/lib/libm-2.30.so' '*/usr/lib/libm.so'
find "$TMP" -name 'libm-2.30.so' -o -name 'libm.so' | head
SRC=$(find "$TMP" -name 'libm-2.30.so' | head -1)
[ -n "$SRC" ]
# remove symlink traps first
rm -f "$SYS/lib/libm.so" "$SYS/usr/lib/libm.so" "$SYS/lib/libm.so.6"
cp -a "$SRC" "$SYS/lib/libm-2.30.so"
ln -sfn libm-2.30.so "$SYS/lib/libm.so.6"
ln -sfn libm.so.6 "$SYS/lib/libm.so"
# usr/lib ld script as a real file (never write through symlink)
rm -f "$SYS/usr/lib/libm.so"
cat >"$SYS/usr/lib/libm.so" <<'EOF'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libm.so.6 )
EOF
ls -la "$SYS/lib/libm-2.30.so" "$SYS/lib/libm.so" "$SYS/usr/lib/libm.so"
file "$SYS/lib/libm-2.30.so"
CXX=$ROOT/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-g++
printf 'int main(){return 0;}\n' > /tmp/t.cpp
$CXX --sysroot="$SYS" /tmp/t.cpp -o /tmp/txx.out
echo cxx_ok
rm -rf "$TMP"
