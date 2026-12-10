#!/usr/bin/env bash
set -oue pipefail

mkdir -p /usr/share/waydroid-extra/images
mkdir -p /usr/share/moonlight

# Fetch latest Android 16 QPR2 OTA JSONs from WayDroid-ATV
SYS_URL=$(curl -sL https://github.io | grep -oE 'https://[^"]+\.zip' | head -n 1)
VEN_URL=$(curl -sL https://github.io | grep -oE 'https://[^"]+\.zip' | head -n 1)

curl -L "$SYS_URL" -o /tmp/system.zip
curl -L "$VEN_URL" -o /tmp/vendor.zip

unzip -j /tmp/system.zip "system.img" -d /usr/share/waydroid-extra/images/
unzip -j /tmp/vendor.zip "vendor.img" -d /usr/share/waydroid-extra/images/
rm -f /tmp/system.zip /tmp/vendor.zip

# Fetch latest Moonlight Android APK
MOONLIGHT_URL=$(curl -sL https://github.com | grep -oE 'https://[^"]+app-release\.apk' | head -n 1)
curl -L "$MOONLIGHT_URL" -o /usr/share/moonlight/moonlight.apk
