#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
CXX=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-g++
# force correct libm links (not relative ../../lib which breaks under lib/)
ln -sfn libm-2.30.so "$SYS/lib/libm.so.6"
ln -sfn libm.so.6 "$SYS/lib/libm.so"
# usr/lib: proper ld script, not relative symlink
cat >"$SYS/usr/lib/libm.so" <<'EOF'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libm.so.6 )
EOF
ls -la "$SYS/lib/libm"* "$SYS/usr/lib/libm"*
readlink -f "$SYS/lib/libm.so"
printf 'int main(){return 0;}\n' > /tmp/t.cpp
$CXX --sysroot="$SYS" /tmp/t.cpp -o /tmp/txx.out
echo cxx_link_ok
file /tmp/txx.out
