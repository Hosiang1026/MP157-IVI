#!/bin/bash
set -eux
SYS=/home/administrator/mp157-dev/sdk/gcc92/gcc-arm-9.2-2019.12-x86_64-arm-none-linux-gnueabihf/arm-none-linux-gnueabihf/libc
cd "$SYS/lib"
for pair in \
  "libpthread.so.0:libpthread.so" \
  "libdl.so.2:libdl.so" \
  "librt.so.1:librt.so" \
  "libresolv.so.2:libresolv.so" \
  "libutil.so.1:libutil.so" \
  "libanl.so.1:libanl.so"
do
  tgt=${pair%%:*}
  link=${pair##*:}
  if [ -e "$tgt" ]; then
    ln -sfn "$tgt" "$link"
  fi
done
# libc: GNU ld script (needs libc_nonshared.a). Never write through a symlink.
rm -f "$SYS/usr/lib/libc.so" "$SYS/lib/libc.so"
cat >"$SYS/usr/lib/libc.so" <<'EOF'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libc.so.6 /usr/lib/libc_nonshared.a  AS_NEEDED ( /lib/ld-linux-armhf.so.3 ) )
EOF
cp -a "$SYS/usr/lib/libc.so" "$SYS/lib/libc.so"
# libm: keep real ELF in lib/, ld script only in usr/lib/
if [ -e "$SYS/lib/libm-2.30.so" ] && file "$SYS/lib/libm-2.30.so" | grep -q ELF; then
  ln -sfn libm-2.30.so "$SYS/lib/libm.so.6"
  ln -sfn libm.so.6 "$SYS/lib/libm.so"
fi
rm -f "$SYS/usr/lib/libm.so"
cat >"$SYS/usr/lib/libm.so" <<'EOF'
/* GNU ld script */
OUTPUT_FORMAT(elf32-littlearm)
GROUP ( /lib/libm.so.6 )
EOF
ln -sfn ../../lib/libpthread.so.0 "$SYS/usr/lib/libpthread.so" 2>/dev/null || true
