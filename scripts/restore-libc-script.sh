#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
file "$SYS/usr/lib/libc.so" "$SYS/lib/libc.so" || true
ls -la "$SYS/usr/lib/libc.so" "$SYS/lib/libc.so" "$SYS/usr/lib/libc_nonshared.a" "$SYS/lib/ld-linux-armhf.so.3" 2>&1 || true
# restore proper GNU ld scripts (board-lib copy / symlink fix destroyed them)
cat >"$SYS/usr/lib/libc.so" <<'EOF'
/* GNU ld script
   Use the shared library, but some functions are only in
   the static library, so try that secondarily.  */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libc.so.6 /usr/lib/libc_nonshared.a  AS_NEEDED ( /lib/ld-linux-armhf.so.3 ) )
EOF
# lib/libc.so must not be a plain .so.6 symlink for executable link tests
rm -f "$SYS/lib/libc.so"
cp -a "$SYS/usr/lib/libc.so" "$SYS/lib/libc.so"
# libm.so linker script (optional but safer)
if [ -e "$SYS/lib/libm.so.6" ]; then
  cat >"$SYS/usr/lib/libm.so" <<'EOF'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libm.so.6 )
EOF
  cp -a "$SYS/usr/lib/libm.so" "$SYS/lib/libm.so"
fi
# keep pthread as real shared link
ln -sfn libpthread.so.0 "$SYS/lib/libpthread.so"
ln -sfn ../../lib/libpthread.so.0 "$SYS/usr/lib/libpthread.so"
file "$SYS/usr/lib/libc.so"
cat "$SYS/usr/lib/libc.so"
# smoke link
printf 'int main(){return 0;}\n' > /tmp/t.c
/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/bin/arm-none-linux-gnueabihf-gcc \
  --sysroot="$SYS" /tmp/t.c -o /tmp/t.out
echo link_ok
