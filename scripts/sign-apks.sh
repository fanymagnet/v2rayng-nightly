#!/usr/bin/env bash
# Checks the APKs in the directory $1 (one per ABI, version $VERSION) and signs them.
set -euo pipefail

read -ra expected <<< "$ABIS"
apks=("$1"/*.apk)
if [ ${#apks[@]} -ne ${#expected[@]} ]; then
  echo "::error::Expected APKs for $ABIS, got ${apks[*]}" >&2
  exit 1
fi

build_tools=$(printf '%s\n' "$ANDROID_HOME"/build-tools/[0-9]* | sort -V | tail -1)
keystore=$(mktemp)
trap 'rm -f "$keystore"' EXIT
base64 -d <<< "$KEYSTORE_BASE64" > "$keystore"

for abi in "${expected[@]}"; do
  apk=$1/v2rayNG_${VERSION}_$abi.apk
  if ! "$build_tools/aapt2" dump badging "$apk" | grep -F "versionName='$VERSION'"; then
    echo "::error::$apk is not version $VERSION" >&2
    exit 1
  fi
  "$build_tools/apksigner" sign --ks "$keystore" --ks-key-alias "$KEY_ALIAS" \
    --ks-pass env:KEYSTORE_PASSWORD --key-pass env:KEY_PASSWORD "$apk"
  "$build_tools/apksigner" verify "$apk"
done
