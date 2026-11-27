#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
CC=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-g++
readlink -f "$SYS/usr/lib/libpthread.so"
readlink -f "$SYS/lib/libpthread.so"
ls -la "$SYS/usr/lib/libpthread.so" "$SYS/lib/libpthread.so" "$SYS/lib/libpthread.so.0"
printf 'int p(){return 0;}\n' > /tmp/t.cpp
$CC --sysroot=$SYS -fPIC -shared /tmp/t.cpp -o /tmp/t.so -lpthread -Wl,-t 2>&1 | grep -E 'pthread|error' | head -20
echo "--- with -L usr/lib ---"
$CC --sysroot=$SYS -fPIC -shared /tmp/t.cpp -o /tmp/t2.so -L$SYS/usr/lib -L$SYS/lib -lpthread -Wl,-t 2>&1 | grep -E 'pthread|error' | head -20
echo "--- with LINUX define ---"
$CC --sysroot=$SYS -fPIC -DEGL_API_FB -DLINUX -shared /tmp/t.cpp -o /tmp/t3.so -L$SYS/usr/lib -L$SYS/lib -lpthread -Wl,--no-undefined 2>&1 | tail -20
