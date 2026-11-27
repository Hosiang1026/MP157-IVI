#!/bin/sh
set -eu

MP=/media/root/TF
MP_ALT=/mnt/tf
LOG=/tmp/ivi-tf-mount.log

log() { echo "$(date '+%H:%M:%S') $*" >>"$LOG" 2>/dev/null || true; }

root_disk() {
  src=$(findmnt -n -o SOURCE / 2>/dev/null || true)
  [ -n "$src" ] || src=$(awk '/ \/ / {print $1; exit}' /proc/mounts)
  src=${src#/dev/}
  src=${src%% *}
  case "$src" in
    mmcblk*p[0-9]*) echo "${src%%p[0-9]*}" ;;
    sd*[0-9]) echo "${src%%[0-9]*}" ;;
    *) echo "$src" ;;
  esac
}

is_root_dev() {
  rd=$(root_disk)
  case "$1" in
    "$rd"|"$rd"p[0-9]*) return 0 ;;
    *) return 1 ;;
  esac
}

fs_of() {
  if command -v blkid >/dev/null 2>&1; then
    blkid -o value -s TYPE "/dev/$1" 2>/dev/null || true
  else
    true
  fi
}

ensure_bind() {
  # if already mounted elsewhere, bind into FileBrowser path
  src=$(findmnt -n -o TARGET -S "/dev/$1" 2>/dev/null | head -1 || true)
  [ -n "$src" ] || return 0
  if [ "$src" = "$MP" ]; then
    return 0
  fi
  mkdir -p "$MP"
  if findmnt -n "$MP" >/dev/null 2>&1; then
    return 0
  fi
  mount --bind "$src" "$MP" 2>>"$LOG" || true
  log "bind $src -> $MP"
}

do_mount() {
  dev=$1
  [ -b "/dev/$dev" ] || return 0
  is_root_dev "$dev" && { log "skip root $dev"; return 0; }
  case "$dev" in
    mmcblk[0-9]|mmcblk[0-9][0-9])
      for p in "/dev/${dev}p"*; do
        [ -b "$p" ] || continue
        do_mount "$(basename "$p")"
        return 0
      done
      ;;
    mmcblk*p[0-9]*) ;;
    *) return 0 ;;
  esac
  if findmnt -n -S "/dev/$dev" >/dev/null 2>&1; then
    log "already mounted $dev"
    ensure_bind "$dev"
    return 0
  fi
  if findmnt -n "$MP" >/dev/null 2>&1; then
    log "$MP busy, skip $dev"
    return 0
  fi
  mkdir -p "$MP" "$MP_ALT"
  fs=$(fs_of "$dev")
  opts=rw,noatime
  case "$fs" in
    vfat|msdos|fat|fat32) opts="$opts,umask=000,iocharset=utf8,errors=continue" ;;
    exfat)
      exfat_bin=
      for c in /sbin/mount.exfat-fuse /usr/sbin/mount.exfat-fuse /opt/ivi/mount.exfat-fuse; do
        [ -x "$c" ] || continue
        exfat_bin=$c
        break
      done
      if [ -z "$exfat_bin" ]; then
        log "exfat-fuse missing, skip $dev"
        return 0
      fi
      "$exfat_bin" -o "rw,umask=000" "/dev/$dev" "$MP" 2>>"$LOG" || {
        log "exfat-fuse fail $dev"
        return 0
      }
      # optional alias
      if ! findmnt -n "$MP_ALT" >/dev/null 2>&1; then
        mount --bind "$MP" "$MP_ALT" 2>>"$LOG" || true
      fi
      log "mounted /dev/$dev -> $MP fs=exfat-fuse"
      return 0
      ;;
    ntfs|ntfs3) opts="$opts,umask=000" ;;
    ext2|ext3|ext4|"") opts="$opts,errors=continue" ;;
    *) log "unsupported fs=$fs on $dev"; return 0 ;;
  esac
  if [ -n "$fs" ]; then
    mount -t "$fs" -o "$opts" "/dev/$dev" "$MP" 2>>"$LOG" || mount -o "$opts" "/dev/$dev" "$MP" 2>>"$LOG" || {
      log "mount fail $dev fs=$fs"
      return 0
    }
  else
    mount -o "$opts" "/dev/$dev" "$MP" 2>>"$LOG" || {
      log "mount fail $dev"
      return 0
    }
  fi
  if ! findmnt -n "$MP_ALT" >/dev/null 2>&1; then
    mount --bind "$MP" "$MP_ALT" 2>>"$LOG" || true
  fi
  log "mounted /dev/$dev -> $MP fs=${fs:-auto}"
}

do_umount() {
  dev=$1
  umount -l "$MP_ALT" 2>>"$LOG" || true
  umount -l "$MP" 2>>"$LOG" || true
  if findmnt -n -S "/dev/$dev" >/dev/null 2>&1; then
    umount -l "/dev/$dev" 2>>"$LOG" || true
    log "umount /dev/$dev"
  fi
  rmdir "$MP" 2>/dev/null || true
  rmdir "$MP_ALT" 2>/dev/null || true
}

scan_all() {
  for d in /sys/block/mmcblk*; do
    [ -e "$d" ] || continue
    name=$(basename "$d")
    is_root_dev "$name" && continue
    found=
    for p in "/dev/${name}p"*; do
      [ -b "$p" ] || continue
      do_mount "$(basename "$p")"
      found=1
      break
    done
    [ -n "$found" ] || do_mount "$name"
  done
}

cmd=${1:-scan}
arg=${2:-}

case "$cmd" in
  add)
    [ -n "$arg" ] || exit 0
    sleep 0.3
    do_mount "$arg"
    ;;
  remove)
    [ -n "$arg" ] || exit 0
    do_umount "$arg"
    ;;
  scan)
    scan_all
    ;;
  *)
    echo "usage: $0 add|remove|scan [dev]" >&2
    exit 1
    ;;
esac
