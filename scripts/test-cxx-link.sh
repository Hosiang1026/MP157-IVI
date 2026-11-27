#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
CXX=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-g++
ls -la "$SYS/lib/libm.so"* "$SYS/usr/lib/libm.so"*
printf 'int main(){return 0;}\n' > /tmp/t.cpp
$CXX --sysroot="$SYS" /tmp/t.cpp -o /tmp/txx.out -Wl,-rpath-link,"$SYS/lib" && echo ok1
$CXX --sysroot="$SYS" /tmp/t.cpp -o /tmp/txx2.out -L"$SYS/lib" -L"$SYS/usr/lib" && echo ok2
# make lib/libm.so a symlink again (soname), keep usr/lib as script
ln -sfn libm.so.6 "$SYS/lib/libm.so"
$CXX --sysroot="$SYS" /tmp/t.cpp -o /tmp/txx3.out && echo ok3
