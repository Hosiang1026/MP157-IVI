#!/bin/sh
FB=/dev/fb0
IMG=/opt/ivi/skoda-early.rgb565

# kill vendor splash + hide fb console cursor ASAP
psplash-write QUIT 2>/dev/null || true
killall -q psplash 2>/dev/null || true
for c in /sys/class/vtconsole/vtcon*; do
  [ -e "$c/bind" ] || continue
  name=$(cat "$c/name" 2>/dev/null || true)
  case "$name" in
    *frame\ buffer*|*frame*buffer*) echo 0 >"$c/bind" 2>/dev/null || true ;;
  esac
done
printf '\033[?25l' >/dev/tty1 2>/dev/null || true
printf '\033[?25l' >/dev/tty0 2>/dev/null || true
echo 0 >/sys/class/graphics/fb0/blank 2>/dev/null || true

# clear residual console glyphs first
if [ -w "$FB" ]; then
  dd if=/dev/zero of="$FB" bs=1228800 count=1 conv=notrunc 2>/dev/null || true
fi

if [ -r "$IMG" ] && [ -w "$FB" ]; then
  dd if="$IMG" of="$FB" bs=1228800 count=1 conv=notrunc,fsync 2>/dev/null || \
    cat "$IMG" >"$FB" 2>/dev/null || true
  dd if="$IMG" of="$FB" bs=1228800 count=1 conv=notrunc 2>/dev/null || true
fi
exit 0
