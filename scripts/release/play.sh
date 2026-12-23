#!/usr/bin/env bash
# Build the Google Play bundle (:app-play, the paid edition) and check it. Uploads nothing.
#
#   scripts/release/play.sh                        # build/play/<version>/PokerPayout-play-v<version>.aab, unsigned
#   scripts/release/play.sh --sign KEYSTORE        # then sign a copy with the upload key; jarsigner asks for
#                                                  # the password here in the terminal
#   scripts/release/play.sh --sign KEYSTORE --alias NAME   # if the key isn't called "upload"
#   scripts/release/play.sh --no-build             # check (and sign) the last bundle built
#
# The password is typed into jarsigner and goes nowhere else: not in a file, a flag or a log. To make the
# upload key once, see store/google-play/README.md.
#
# F-Droid and GitHub releases are :app, through release.sh; this script never touches them.
set -euo pipefail
RELEASE_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$RELEASE_SCRIPTS/lib/common.sh"
ROOT="$(checkout_root "$RELEASE_SCRIPTS")"

BUILD=1; KEYSTORE=""; ALIAS=upload
while (( $# )); do
  case "$1" in
    --no-build) BUILD=0 ;;
    --sign) shift; KEYSTORE="${1:?--sign needs a keystore file}" ;;
    --alias) shift; ALIAS="${1:?--alias needs a name}" ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
  shift
done
if [[ -n $KEYSTORE ]]; then
  [[ -f $KEYSTORE ]] || die "no keystore at $KEYSTORE"
  KEYSTORE="$(realpath "$KEYSTORE")"
fi

VERSION="$(sed -n 's/^ *versionName = "\(.*\)"/\1/p' "$ROOT/app/build.gradle.kts")"
CODE="$(sed -n 's/^ *versionCode = \([0-9]*\)/\1/p' "$ROOT/app/build.gradle.kts")"
PLAY_ID="$(sed -n 's/^ *applicationId = "\(.*\)"/\1/p' "$ROOT/app-play/build.gradle.kts")"
[[ -n $VERSION && -n $CODE && -n $PLAY_ID ]] || die "can't read the version or the application ID"
OUT="$ROOT/build/play/$VERSION"; AAB="$OUT/PokerPayout-play-v$VERSION.aab"
mkdir -p "$OUT"
printf 'Google Play bundle: %s %s (%s)\n' "$PLAY_ID" "$VERSION" "$CODE"

REQUIRED_JDK="$(required_jdk "$ROOT")"
RELEASE_JDK="$(find_jdk "$REQUIRED_JDK")" || die "no JDK $REQUIRED_JDK found"

if (( BUILD )); then
  start=$(date +%s); log="$OUT/gradle.log"
  if ! gradle_run "$ROOT" ./gradlew :app-play:bundleRelease >"$log" 2>&1; then
    line_bad build "gradle :app-play:bundleRelease failed"; show_log_tail "$log" 30; exit 1
  fi
  cp "$ROOT/app-play/build/outputs/bundle/release/app-play-release.aab" "$AAB"
  line_ok build ":app-play:bundleRelease in $(elapsed "$start")"
fi
[[ -f $AAB ]] || die "no bundle at ${AAB#"$ROOT"/} (leave out --no-build)"

python3 "$RELEASE_SCRIPTS/lib/check_aab.py" "$AAB" --id "$PLAY_ID" --version "$VERSION" --code "$CODE" --target 36 \
  || die "the bundle failed its checks"

if [[ -n $KEYSTORE ]]; then
  signed="$OUT/PokerPayout-play-v$VERSION-signed.aab"
  rm -f "$signed"
  "$RELEASE_JDK/bin/jarsigner" -sigalg SHA256withRSA -digestalg SHA-256 \
    -keystore "$KEYSTORE" -signedjar "$signed" "$AAB" "$ALIAS" || { rm -f "$signed"; die "jarsigner failed"; }
  "$RELEASE_JDK/bin/jarsigner" -verify "$signed" | grep -q '^jar verified' || die "the signed bundle doesn't verify"
  line_ok signed "${signed#"$ROOT"/}"
else
  line_ok unsigned "${AAB#"$ROOT"/}"
  note "to sign it for upload: scripts/release/play.sh --no-build --sign <upload keystore>"
fi
