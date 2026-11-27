#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
# libc/lib/libpthread.so wrongly points to ../../lib (outside sysroot)
ln -sfn libpthread.so.0 "$SYS/lib/libpthread.so"
ls -la "$SYS/lib/libpthread.so"
readlink -f "$SYS/lib/libpthread.so"
