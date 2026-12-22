#!/bin/zsh
# Builds Kitty and installs it on a connected iPhone (USB or same Wi-Fi, unlocked).
# Usage: scripts/install-on-iphone.sh [device-udid]   (default: the first connected iPhone)
#
# With a free Apple ID the install stops opening after 7 days. Run this again to renew it;
# your data stays on the phone.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${TMPDIR:-/tmp}/kitty-device-build"

DEVICE="${1:-$(xcrun devicectl list devices 2>/dev/null \
  | awk '/ (connected|available) / && /iPhone/ && !/simulated/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9A-F]{8}-[0-9A-F]{16}$/) { print $i; exit } }')}"
if [[ -z "$DEVICE" ]]; then
  echo "No connected iPhone found. Plug it in, unlock it, and trust this Mac." >&2
  exit 1
fi

cd "$ROOT"
xcodegen generate >/dev/null
# Every commit gets a higher build number, shown in Settings > About.
NUMBER="$(git rev-list --count HEAD)"
echo "Building $NUMBER for $DEVICE…"
xcodebuild build -scheme Kitty -configuration Debug -destination "id=$DEVICE" \
  -allowProvisioningUpdates -derivedDataPath "$BUILD" CURRENT_PROJECT_VERSION="$NUMBER" -quiet

APP="$BUILD/Build/Products/Debug-iphoneos/Kitty.app"
echo "Installing…"
xcrun devicectl device install app --device "$DEVICE" "$APP" >/dev/null
xcrun devicectl device process launch --device "$DEVICE" app.kitty.Kitty >/dev/null
echo "Receipt is installed and open on your iPhone."
