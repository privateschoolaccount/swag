#!/usr/bin/env bash
# Install the Sunshine streaming host from LizardByte's official release RPM.
#
# Sunshine is no longer part of the Bazzite base image. The RPM (rather than the
# flatpak) is used so the executable keeps the privileges/capabilities and
# /dev/uinput access that KMS and virtual-input capture need; it is built for
# the same Fedora release as the base image.
set -euo pipefail

FEDORA_VERSION=$(rpm -E %fedora)
echo "Installing Sunshine for Fedora ${FEDORA_VERSION}"

RELEASE_JSON=$(mktemp)
trap 'rm -f "$RELEASE_JSON"' EXIT
curl -fsSL --retry 5 --retry-delay 5 \
    "https://api.github.com/repos/LizardByte/Sunshine/releases/latest" -o "$RELEASE_JSON"

RPM_URL=$(python3 - "$FEDORA_VERSION" "$RELEASE_JSON" <<'PY'
import json, sys
version, path = sys.argv[1], sys.argv[2]
suffix = ".fc%s.x86_64.rpm" % version
for asset in json.load(open(path))["assets"]:
    name = asset["name"]
    if name.startswith("Sunshine-") and name.endswith(suffix):
        print(asset["browser_download_url"])
        break
else:
    raise SystemExit("ERROR: no Sunshine RPM for Fedora %s in the latest release" % version)
PY
)

RPM_FILE=/tmp/sunshine.rpm
echo "Downloading ${RPM_URL}"
curl -fL --retry 5 --retry-delay 5 "$RPM_URL" -o "$RPM_FILE"

echo "Installing Sunshine"
dnf5 -y install "$RPM_FILE"
rm -f "$RPM_FILE"

command -v sunshine > /dev/null || { echo "ERROR: sunshine binary was not installed" >&2; exit 1; }
sunshine --version
