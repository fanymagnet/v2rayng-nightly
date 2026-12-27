#!/usr/bin/env bash
# Appends the run number to versionName in the Gradle file $1 and prints the new version.
set -euo pipefail

base=$(grep -m1 -oP '^\s*versionName = "\K[^"]+' "$1" || true)
# The update check in the app compares versions number by number and fails on anything else.
if ! [[ $base =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::versionName \"$base\" is not X.Y.Z, the update check in the app would break" >&2
  exit 1
fi

version=$base.$GITHUB_RUN_NUMBER
sed -i "s/versionName = \"$base\"/versionName = \"$version\"/" "$1"
echo "$version"
