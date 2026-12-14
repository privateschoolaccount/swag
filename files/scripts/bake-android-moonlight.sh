#!/usr/bin/env bash
# Bake the Waydroid Android system/vendor images and the Moonlight APK into the
# image so the console boots without downloading ~1.4 GB first.
#
# The OTA channels are the same ones `waydroid init` uses; each answer is a JSON
# document whose first `response` entry carries the zip URL and its SHA-256.
# Images are extracted into Waydroid's "preinstalled images" directory, which
# `waydroid init -i <dir>` picks up without touching the network.
set -euo pipefail

IMAGES_DIR=/usr/share/waydroid-extra/images
MOONLIGHT_DIR=/usr/share/moonlight

# GAPPS includes the Play Store; switch to VANILLA.json for a smaller image.
SYSTEM_OTA="https://ota.waydro.id/system/lineage/waydroid_x86_64/GAPPS.json"
VENDOR_OTA="https://ota.waydro.id/vendor/waydroid_x86_64/MAINLINE.json"
MOONLIGHT_URL="https://github.com/moonlight-stream/moonlight-android/releases/latest/download/app-nonRoot-release.apk"

mkdir -p "$IMAGES_DIR" "$MOONLIGHT_DIR"

fetch_ota() {
    local json_url=$1 destination=$2
    local json_file url sha256 filename

    json_file=$(mktemp)
    curl -fsSL --retry 5 --retry-delay 5 "$json_url" -o "$json_file"
    mapfile -t entry < <(python3 - "$json_file" <<'PY'
import json, sys
response = json.load(open(sys.argv[1]))["response"][0]
print(response["url"])
print(response["id"])
print(response["filename"])
PY
)
    rm -f "$json_file"
    if [ "${#entry[@]}" -ne 3 ]; then
        echo "ERROR: could not read the OTA channel ${json_url}" >&2
        exit 1
    fi
    url=${entry[0]}
    sha256=${entry[1]}
    filename=${entry[2]}

    echo "Downloading ${filename}"
    curl -fL --retry 5 --retry-delay 5 "$url" -o "$destination"
    echo "${sha256}  ${destination}" | sha256sum --check --status \
        || { echo "ERROR: checksum mismatch for ${filename}" >&2; exit 1; }
    echo "${filename} ${sha256}" >> "${IMAGES_DIR}/.baked-images"
}

fetch_ota "$SYSTEM_OTA" /tmp/waydroid-system.zip
fetch_ota "$VENDOR_OTA" /tmp/waydroid-vendor.zip

# The zips contain system.img / vendor.img at the top level; extract them the
# same way Waydroid's own image downloader does.
python3 - /tmp/waydroid-system.zip "$IMAGES_DIR" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY
python3 - /tmp/waydroid-vendor.zip "$IMAGES_DIR" <<'PY'
import sys, zipfile
zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])
PY
rm -f /tmp/waydroid-system.zip /tmp/waydroid-vendor.zip

for image in system.img vendor.img; do
    if [ ! -s "${IMAGES_DIR}/${image}" ]; then
        echo "ERROR: ${IMAGES_DIR}/${image} is missing after extraction" >&2
        exit 1
    fi
done

# Moonlight is sideloaded into Waydroid on first boot and again whenever this
# checksum changes, i.e. a BlueBuild update is the Android app update channel.
echo "Downloading Moonlight"
curl -fL --retry 5 --retry-delay 5 "$MOONLIGHT_URL" -o "${MOONLIGHT_DIR}/moonlight.apk"
sha256sum "${MOONLIGHT_DIR}/moonlight.apk" | cut -d' ' -f1 > "${MOONLIGHT_DIR}/moonlight.apk.sha256"
python3 - "${MOONLIGHT_DIR}/moonlight.apk" <<'PY'
import sys, zipfile
if not zipfile.is_zipfile(sys.argv[1]):
    raise SystemExit(f"ERROR: {sys.argv[1]} is not an APK/zip")
PY

ls -lh "$IMAGES_DIR" "${MOONLIGHT_DIR}/moonlight.apk"
