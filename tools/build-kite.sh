#!/usr/bin/env bash
# =============================================================================
#  Builds the patched Kite AOS APK that setup.sh installs.
#
#  Upstream Kite (KITE_REPO at KITE_TAG from kite/version.env) + kite/patches/*.patch,
#  flavor foss/mobile, release, arm64 only, versionName KITE_VERSION.
#
#  Signing (optional): without a key the APK stays unsigned (fine for a test build).
#  The values come from the environment or from kite.env (loaded if present).
#    KITE_KEYSTORE      PKCS12 keystore file
#    KITE_KEY_ALIAS     key alias
#    KITE_KEY_PASSWORD  password of keystore and key
#  Updates over an installed Kite only work with the same key (adb install -r).
#
#  Needs JDK 21, git, python3 and an Android SDK (ANDROID_HOME). On small machines
#  R8 runs out of memory unless nothing else is running; the build uses one worker.
#
#  tools/build-kite.sh            -> out/kite-aos-<version>-arm64.apk + out/SHA256SUMS
#  OUT=dir WORK=dir tools/build-kite.sh
# =============================================================================
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$(pwd)
# shellcheck disable=SC1091
. "$ROOT/kite/version.env"
if [ -f "$ROOT/kite.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$ROOT/kite.env"
  set +a
fi
OUT="${OUT:-$ROOT/out}"
WORK="${WORK:-$ROOT/.cache/kite-src}"
APK_NAME="kite-aos-$KITE_VERSION-arm64.apk"

log() { echo "==> $*"; }
die() { echo "ERROR: $*" >&2; exit 1; }
sha256() { if command -v sha256sum >/dev/null; then sha256sum "$@"; else shasum -a 256 "$@"; fi; }

[ -n "${ANDROID_HOME:-}" ] || die "ANDROID_HOME is not set."
command -v java >/dev/null || die "java (JDK 21) is missing."
command -v python3 >/dev/null || die "python3 is missing."

# ----------------------------------------------------------------------------- source + patches
log "Kite $KITE_TAG from $KITE_REPO"
rm -rf "$WORK"
mkdir -p "$(dirname "$WORK")" "$OUT"
git -c advice.detachedHead=false clone --quiet --depth 1 --branch "$KITE_TAG" "$KITE_REPO" "$WORK"

for patch in "$ROOT"/kite/patches/*.patch; do
  log "Patch $(basename "$patch")"
  git -C "$WORK" apply "$patch"
done

# versionName and arm64-only build (the tablets have a 64-bit userspace, halves the APK)
python3 - "$WORK" "$KITE_VERSION" <<'PY'
import re, sys
work, version = sys.argv[1], sys.argv[2]

path = f"{work}/gradle/libs.versions.toml"
text = open(path).read()
text, count = re.subn(r'^versionName = ".*"$', f'versionName = "{version}"', text, flags=re.M)
assert count == 1, "versionName not found in libs.versions.toml"
open(path, "w").write(text)

path = f"{work}/presentation-core-application/build.gradle.kts"
text = open(path).read()
anchor = '    namespace = "presentation.core.application"\n'
assert text.count(anchor) == 1, "namespace not found in build.gradle.kts"
text = text.replace(anchor, anchor + '\n    defaultConfig {\n        ndk { abiFilters += "arm64-v8a" }\n    }\n')
open(path, "w").write(text)
PY

# ----------------------------------------------------------------------------- signing
if [ -n "${KITE_KEYSTORE:-}" ]; then
  [ -f "$KITE_KEYSTORE" ] || die "KITE_KEYSTORE not found: $KITE_KEYSTORE"
  : "${KITE_KEY_ALIAS:?KITE_KEY_ALIAS is missing}" "${KITE_KEY_PASSWORD:?KITE_KEY_PASSWORD is missing}"
  mkdir -p "$WORK/configure/signing" "$WORK/configure/secrets"
  cp "$KITE_KEYSTORE" "$WORK/configure/signing/yahk.release"
  printf 'releaseKey=%s\nreleasePassword=%s\n' "$KITE_KEY_ALIAS" "$KITE_KEY_PASSWORD" \
    > "$WORK/configure/secrets/signing.properties"
  log "Signing with alias $KITE_KEY_ALIAS"
else
  log "No KITE_KEYSTORE – the APK stays unsigned"
fi

# ----------------------------------------------------------------------------- build
echo "sdk.dir=$ANDROID_HOME" > "$WORK/local.properties"
INIT="$WORK/no-lint.gradle"
echo 'allprojects { tasks.configureEach { if (name.startsWith("lint")) enabled = false } }' > "$INIT"

for attempt in 1 2 3; do
  log "Gradle build (attempt $attempt)"
  if (cd "$WORK" && ./gradlew --no-daemon --max-workers=1 -I "$INIT" \
      -Pkotlin.compiler.execution.strategy=in-process \
      -Dorg.gradle.jvmargs="-Xmx4g -XX:MaxMetaspaceSize=1g" \
      :presentation-core-application:assembleFossMobileRelease); then
    break
  fi
  [ "$attempt" -lt 3 ] || die "Gradle build failed."
  log "Build failed, retrying in 30 s (Maven Central sometimes answers 429)"
  sleep 30
done

# ----------------------------------------------------------------------------- result
BUILT=$(find "$WORK/presentation-core-application/build/outputs/apk/fossMobile/release" -name '*.apk' | head -1)
[ -n "$BUILT" ] || die "No APK found."
case "$BUILT" in
  *-unsigned.apk) APK_NAME="kite-aos-$KITE_VERSION-arm64-unsigned.apk" ;;
esac
cp "$BUILT" "$OUT/$APK_NAME"
(cd "$OUT" && sha256 "$APK_NAME" > SHA256SUMS)
log "Done: $OUT/$APK_NAME"
cat "$OUT/SHA256SUMS"
