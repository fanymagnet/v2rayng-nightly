#!/usr/bin/env bash
# Prints true if the latest release was built from $FINGERPRINT, false otherwise.
set -euo pipefail

# Only a missing release means "build": any other error must not end in a duplicate release.
if ! release=$(gh release view --json body --jq .body 2>&1) && [ "$release" != "release not found" ]; then
  echo "$release" >&2
  exit 1
fi

[[ $release == *"<!-- fingerprint: $FINGERPRINT -->"* ]] && echo true || echo false
