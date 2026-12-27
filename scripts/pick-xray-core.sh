#!/usr/bin/env bash
# Updates go.mod of AndroidLibXrayLite (the current directory) to Xray-core $XRAY_SHA
# and prints the commit to build with. AndroidLibXrayLite lags behind breaking Xray-core changes:
# until it catches up, it is built with the Xray-core from its go.mod rather than not built at all.
set -euo pipefail

declare -A compilers=(
  [armeabi-v7a]="arm armv7a-linux-androideabi"
  [arm64-v8a]="arm64 aarch64-linux-android"
)

# golang.org/x/mobile/asset needs cgo: the check builds with the NDK compiler.
# With -trimpath, as in gomobile bind: otherwise bind compiles everything again.
builds() {
  local abi arch target
  for abi in $ABIS; do
    read -r arch target <<< "${compilers[$abi]}"
    CC=$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/linux-x86_64/bin/$target$ANDROID_API-clang \
      CGO_ENABLED=1 GOOS=android GOARCH=$arch go build -trimpath ./ || return
  done
}

# Outside the condition: failing to download Xray-core is not an incompatibility.
go mod download "github.com/xtls/xray-core@$XRAY_SHA"

if go get "github.com/xtls/xray-core@$XRAY_SHA" && go mod tidy && builds; then
  echo "$XRAY_SHA"
  exit
fi

git checkout go.mod go.sum
version=$(go list -m -f '{{.Version}}' github.com/xtls/xray-core)
# The commit hash of a pseudo-version, or the whole tag.
gh api "repos/XTLS/Xray-core/commits/${version##*-}" --jq .sha
echo "::warning::AndroidLibXrayLite does not build with Xray-core ${XRAY_SHA::7}," \
  "using $version from its go.mod" >&2
