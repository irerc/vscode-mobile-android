#!/usr/bin/env bash
# Put a built APK on the phone's Download folder and prove it arrived intact.
#
# This exists because every "official" channel from the container to the device is
# capped well below the APK's size: /app/export refuses anything this large, SAF push
# stops at 32 MiB per call and needs a user-granted tree, the WeChat channel allows
# 20 MiB, and a browser download needs the foreground and ends up being a favour
# asked of whoever is holding the phone. Meanwhile the container itself runs on the
# phone's data partition and can see /sdcard, so a plain copy is all that is needed -
# Download is one of the few places the device policy allows writing to.
#
# The copy is verified on the device side, not just here, because the failure that
# matters is a truncated file that still looks present.
set -u
export LANG=C.UTF-8 LC_ALL=C.UTF-8

APK="${1:-dist/vscode-mobile-L.apk}"
NAME="${2:-$(basename "$APK")}"
DEST="/sdcard/Download/$NAME"

[ -f "$APK" ] || { printf 'FAIL  %s not found\n' "$APK"; exit 1; }

local_sum=$(sha256sum "$APK" | cut -d' ' -f1)
local_size=$(stat -c %s "$APK")
printf 'local  %s bytes  sha256 %s\n' "$local_size" "$local_sum"

cp -f "$APK" "$DEST" || { printf 'FAIL  copy to %s\n' "$DEST"; exit 1; }

[ -f "$DEST" ] || { printf 'FAIL  %s missing after copy\n' "$DEST"; exit 1; }
dev_size=$(stat -c %s "$DEST")
dev_sum=$(sha256sum "$DEST" | cut -d' ' -f1)
printf 'device %s bytes  sha256 %s\n' "$dev_size" "$dev_sum"

if [ "$dev_size" != "$local_size" ] || [ "$dev_sum" != "$local_sum" ]; then
  printf 'FAIL  device copy differs from the built APK\n'
  exit 1
fi

printf 'DELIVERED %s\n' "$DEST"
printf 'next   on the phone: 文件管理 → 下载 → 点 %s → 安装（覆盖安装即可）\n' "$NAME"