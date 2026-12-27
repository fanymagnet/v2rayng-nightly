#!/usr/bin/env bats
# Commands that need the network, the NDK or the Android SDK are replaced with stubs in $PATH.

bats_require_minimum_version 1.5.0

setup() {
  scripts=$BATS_TEST_DIRNAME/../scripts
  cd "$BATS_TEST_TMPDIR"
  mkdir bin
  PATH=$PWD/bin:$PATH
}

stub() {
  printf '#!/usr/bin/env bash\necho "%s $*" >> "%s/calls"\n%s\n' "$1" "$PWD" "$2" > "bin/$1"
  chmod +x "bin/$1"
}

# up-to-date.sh

@test "up-to-date: true for the same fingerprint" {
  stub gh 'printf "notes\n<!-- fingerprint: a@1 b@2 -->\n"'
  FINGERPRINT="a@1 b@2" run -0 "$scripts/up-to-date.sh"
  [ "$output" = true ]
}

@test "up-to-date: false for another fingerprint" {
  stub gh 'echo "<!-- fingerprint: a@1 b@2 -->"'
  FINGERPRINT="a@1 b@3" run -0 "$scripts/up-to-date.sh"
  [ "$output" = false ]
}

@test "up-to-date: false when there is no release yet" {
  stub gh 'echo "release not found" >&2; exit 1'
  FINGERPRINT=a@1 run -0 "$scripts/up-to-date.sh"
  [ "$output" = false ]
}

@test "up-to-date: fails on any other error" {
  stub gh 'echo "HTTP 502" >&2; exit 1'
  FINGERPRINT=a@1 run -1 "$scripts/up-to-date.sh"
  [ "$output" = "HTTP 502" ]
}

# pick-xray-core.sh

setup_pick() {
  export XRAY_SHA=1111111111111111 ABIS="armeabi-v7a arm64-v8a" ANDROID_API=24 ANDROID_NDK_HOME=/ndk
  export VERSION_IN_GO_MOD=v1.260327.1-0.20261222153708-cb0b20ee851d
  stub git ''
  stub gh 'echo "sha-of-${2##*/}"'
}

@test "pick: latest Xray-core when both ABIs build" {
  setup_pick
  stub go '[ "$1" != build ] || echo "$GOARCH $CC" >> built'
  run -0 --separate-stderr "$scripts/pick-xray-core.sh"
  [ "$output" = "$XRAY_SHA" ]
  bin=/ndk/toolchains/llvm/prebuilt/linux-x86_64/bin
  [ "$(< built)" = "arm $bin/armv7a-linux-androideabi24-clang
arm64 $bin/aarch64-linux-android24-clang" ]
}

@test "pick: fails without a fallback when the download fails" {
  setup_pick
  stub go '[ "$1 $2" != "mod download" ]'
  run -1 "$scripts/pick-xray-core.sh"
  ! grep -q '^go get\|^git' calls
}

@test "pick: Xray-core from go.mod when any step fails" {
  setup_pick
  for failure in '"$1" = get' '"$1 $2" = "mod tidy"' '"$GOARCH" = arm' '"$GOARCH" = arm64'; do
    rm -f calls
    stub go "[ \"\$1\" != list ] || echo \$VERSION_IN_GO_MOD; ! [ $failure ]"
    run -0 --separate-stderr "$scripts/pick-xray-core.sh"
    [ "$output" = sha-of-cb0b20ee851d ]
    [[ $stderr == *"::warning::"*"1111111,"*"$VERSION_IN_GO_MOD"* ]]
    grep -qx 'git checkout go.mod go.sum' calls
  done
}

@test "pick: tag in go.mod" {
  setup_pick
  VERSION_IN_GO_MOD=v26.12.22
  stub go '[ "$1" != list ] || echo $VERSION_IN_GO_MOD; [ "$1" != build ]'
  run -0 --separate-stderr "$scripts/pick-xray-core.sh"
  [ "$output" = sha-of-v26.12.22 ]
}

@test "pick: fails when the commit from go.mod is not resolved" {
  setup_pick
  stub go '[ "$1" != list ] || echo $VERSION_IN_GO_MOD; [ "$1" != build ]'
  stub gh 'exit 1'
  run -1 "$scripts/pick-xray-core.sh"
}

# set-version.sh

@test "version: run number appended" {
  printf '    versionCode = 769\n    versionName = "2.4.9"\n' > build.gradle.kts
  GITHUB_RUN_NUMBER=171 run -0 "$scripts/set-version.sh" build.gradle.kts
  [ "$output" = 2.4.9.171 ]
  [ "$(< build.gradle.kts)" = '    versionCode = 769
    versionName = "2.4.9.171"' ]
}

@test "version: fails on anything but X.Y.Z" {
  for version in 2.5 2.5.0-beta 2.5.0.1; do
    echo "versionName = \"$version\"" > build.gradle.kts
    GITHUB_RUN_NUMBER=171 run -1 "$scripts/set-version.sh" build.gradle.kts
    [[ $output == *"\"$version\" is not X.Y.Z"* ]]
    [ "$(< build.gradle.kts)" = "versionName = \"$version\"" ]
  done
}

@test "version: fails without versionName" {
  echo 'versionCode = 769' > build.gradle.kts
  GITHUB_RUN_NUMBER=171 run -1 "$scripts/set-version.sh" build.gradle.kts
  [[ $output == *'"" is not X.Y.Z'* ]]
}

# release-notes.sh

setup_notes() {
  export V2RAYNG_SHA=aaaaaaaaaa LIBXRAY_SHA=bbbbbbbbbb HEVTUN_SHA=cccccccccc XRAY_SHA=dddddddddd
  export BUILT_XRAY_SHA=$XRAY_SHA NDK_VERSION=30.0 FINGERPRINT="a@1 b@2"
  stub go 'echo go1.27.5'
}

@test "notes: latest Xray-core" {
  setup_notes
  run -0 "$scripts/release-notes.sh"
  [[ $output == *"- Xray-core: XTLS/Xray-core@ddddddd"* ]]
  [[ $output == *"- Go: go1.27.5"* ]]
  [[ $output != *"does not build"* ]]
}

@test "notes: Xray-core from go.mod" {
  setup_notes
  BUILT_XRAY_SHA=eeeeeeeeee run -0 "$scripts/release-notes.sh"
  [[ $output == *"- Xray-core: XTLS/Xray-core@eeeeeee"* ]]
  [[ $output == *"does not build with the latest XTLS/Xray-core@ddddddd yet"* ]]
}

@test "notes: up-to-date.sh finds the fingerprint" {
  setup_notes
  "$scripts/release-notes.sh" > notes
  stub gh "cat '$PWD/notes'"
  run -0 "$scripts/up-to-date.sh"
  [ "$output" = true ]
}

# sign-apks.sh

setup_sign() {
  export VERSION=2.4.9.171 ABIS="armeabi-v7a arm64-v8a" ANDROID_HOME=$PWD/sdk
  export KEYSTORE_BASE64=a2V5 KEY_ALIAS=alias KEYSTORE_PASSWORD=x KEY_PASSWORD=y
  mkdir -p sdk/build-tools/{9.0.0,37.0.0} release
  touch release/v2rayNG_2.4.9.171_{armeabi-v7a,arm64-v8a}.apk
  stub aapt2 "echo \"package: versionName='2.4.9.171' x\""
  stub apksigner ''
  mv bin/aapt2 bin/apksigner sdk/build-tools/37.0.0/
}

@test "sign: every APK is signed and verified" {
  setup_sign
  run -0 "$scripts/sign-apks.sh" release
  [ "$(grep -c '^apksigner sign .*--ks-key-alias alias' calls)" = 2 ]
  [ "$(grep -c '^apksigner verify' calls)" = 2 ]
}

@test "sign: fails when an APK is missing or extra" {
  setup_sign
  touch release/v2rayNG_2.4.9.171_universal.apk
  run -1 "$scripts/sign-apks.sh" release
  rm release/*{universal,arm64-v8a}.apk
  run -1 "$scripts/sign-apks.sh" release
  [ ! -e calls ]
}

@test "sign: fails on another version in the APK" {
  setup_sign
  sed -i 's/2\.4\.9\.171/2.4.9/' sdk/build-tools/37.0.0/aapt2
  run -1 "$scripts/sign-apks.sh" release
  [[ $output == *"is not version 2.4.9.171"* ]]
  ! grep -q '^apksigner' calls
}

@test "sign: fails when the signature is not verified" {
  setup_sign
  echo '[ "$1" != verify ]' >> sdk/build-tools/37.0.0/apksigner
  run -1 "$scripts/sign-apks.sh" release
}
