#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
# sizes: real libs are large; destroyed ones are tiny scripts
ls -la "$SYS/lib"/libc-*.so "$SYS/lib"/libm-*.so "$SYS/lib"/libpthread-*.so "$SYS/lib"/ld-*.so
file "$SYS/lib"/libm-2.30.so "$SYS/lib"/libc-2.30.so
head -c 200 "$SYS/lib/libm-2.30.so"; echo
# find original tarball / backup
find /home/administrator/mp157-dev/sdk/gcc92 -name 'libm-2.30.so' 2>/dev/null
ls /home/administrator/mp157-dev/downloads/ 2>/dev/null | head
ls /home/administrator/mp157-dev/sdk/gcc92/*.tar* 2>/dev/null || true
ls /home/administrator/mp157-dev/sdk/gcc92/*.xz 2>/dev/null || true
