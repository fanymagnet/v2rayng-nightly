#!/usr/bin/env bash
# Prints the release notes. The update dialog in the app shows them as plain text:
# no tables or links, GitHub turns owner/repo@commit into a link itself.
set -euo pipefail

cat <<EOF
- v2rayNG: 2dust/v2rayNG@${V2RAYNG_SHA::7}
- AndroidLibXrayLite: 2dust/AndroidLibXrayLite@${LIBXRAY_SHA::7}
- hev-socks5-tunnel: heiher/hev-socks5-tunnel@${HEVTUN_SHA::7}
- Xray-core: XTLS/Xray-core@${BUILT_XRAY_SHA::7}
- Go: $(go -C AndroidLibXrayLite env GOVERSION)
- NDK: $NDK_VERSION
EOF

if [ "$BUILT_XRAY_SHA" != "$XRAY_SHA" ]; then
  echo
  echo "AndroidLibXrayLite does not build with the latest XTLS/Xray-core@${XRAY_SHA::7} yet," \
    "so it uses the Xray-core from its go.mod."
fi

echo
echo "<!-- fingerprint: $FINGERPRINT -->"
