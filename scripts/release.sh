#!/bin/zsh
# Builds a release others can open: one binary for Apple Silicon and Intel, signed with Developer ID,
# notarized by Apple, stapled, packed in a DMG, then opened and checked.
#   scripts/release.sh 0.1.2                 test, build, sign, notarize, staple, package, check the DMG
#   scripts/release.sh 0.1.2 --check         only check that everything needed is in place, build nothing
#   scripts/release.sh 0.1.2 --no-notarize   rehearsal from any commit: the same, but nothing is sent to Apple's
#                                            notary; what the notary insists on is checked here instead.
#                                            GitHub Actions runs this on every change with TYPESONG_SIGN_IDENTITY=-
#                                            (no certificate there, so signed ad hoc).
# Needs, once:
#   1. Full Xcode, selected with xcode-select.
#   2. A "Developer ID Application" certificate in the keychain (Streetside Films LLC has one).
#   3. A notarytool keychain profile. The first that works is used: $TYPESONG_NOTARY_PROFILE, then
#      "typesong-notary", then "streetside-notary" (the Streetside Films App Store Connect API key profile,
#      which needs no Apple ID password). To make a Typesong-only profile instead:
#        xcrun notarytool store-credentials typesong-notary --apple-id <you> --team-id <team>
#      Nothing secret is stored in this repo.
# The source must be the commit tagged v<version>, so the DMG matches the release it is attached to.
# TYPESONG_ALLOW_UNTAGGED=1 skips that check for a test build.
# Every build starts from an empty folder and is numbered from its commit, so the same commit, Xcode and
# certificate give the same code hashes (cdhash in RESULT.txt).
# Nothing is uploaded or published; the last line prints the upload command for you to run.
set -euo pipefail
cd "$(dirname "$0")/.."

USAGE="usage: scripts/release.sh <version> [--check | --no-notarize], e.g. 0.1.2"
VERSION="${1:?$USAGE}"
CHECK_ONLY=0; NOTARIZE=1
case "${2:-}" in
  "") ;;
  --check) CHECK_ONLY=1 ;;
  --no-notarize) NOTARIZE=0 ;;
  *) echo "$USAGE" >&2; exit 1 ;;
esac
TAG="v$VERSION"
fail() { echo "STOP: $*" >&2; exit 1; }

echo "==> Checking what a release needs"

# One binary for both chips needs full Xcode; the Command Line Tools alone can't build two architectures at once.
[[ "$(xcode-select -p 2>/dev/null)" == *Xcode*.app* ]] || fail "Full Xcode is needed (App Store), then: sudo xcode-select -s /Applications/Xcode.app"
echo "    Xcode:    $(xcode-select -p)"

# Everything that goes into the app, or checks it, must be exactly the tagged commit, with no stray files.
TAGGED="$(git rev-parse -q --verify "refs/tags/$TAG^{commit}" 2>/dev/null || true)"
HEAD_SHA="$(git rev-parse HEAD)"
CHANGES="$(git status --porcelain -- Sources Tests Engine Package.swift scripts desktop/src-tauri/icons)"
if (( NOTARIZE )) && [[ "${TYPESONG_ALLOW_UNTAGGED:-0}" != 1 ]]; then
  [[ -n "$TAGGED" ]] || fail "There is no tag $TAG here. Run: git fetch --tags"
  [[ "$HEAD_SHA" == "$TAGGED" ]] || fail "This checkout is at ${HEAD_SHA:0:7}, but $TAG is ${TAGGED:0:7}. Run: git checkout $TAG"
  [[ -z "$CHANGES" ]] || fail "The source differs from $TAG (git status shows what). A release must be built from the tag as is."
  echo "    Source:   $TAG (${HEAD_SHA:0:7}), unmodified"
else
  echo "    Source:   ${HEAD_SHA:0:7}${CHANGES:+ plus uncommitted changes} (test build, not a release)"
fi

# Signing identity: an explicit Developer ID, else the first one in the keychain.
IDENTITY="${TYPESONG_SIGN_IDENTITY:-}"
ADHOC=0; [[ "$IDENTITY" == - ]] && (( ! NOTARIZE )) && ADHOC=1
(( ADHOC )) || [[ "$IDENTITY" == "Developer ID Application:"* ]] || IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)"
[[ -n "$IDENTITY" ]] || fail "No 'Developer ID Application' certificate in the keychain. Create one at developer.apple.com, Certificates, then rerun."
(( ADHOC )) && echo "    Signing:  ad hoc (no certificate)" || echo "    Signing:  $IDENTITY"

# Notary profile: the first one Apple accepts.
PROFILE=""
if (( NOTARIZE )); then
  for p in ${TYPESONG_NOTARY_PROFILE:-} typesong-notary streetside-notary; do
    if xcrun notarytool history --keychain-profile "$p" >/dev/null 2>&1; then PROFILE="$p"; break; fi
  done
  [[ -n "$PROFILE" ]] || fail "No working notary profile (tried ${TYPESONG_NOTARY_PROFILE:+$TYPESONG_NOTARY_PROFILE, }typesong-notary, streetside-notary). Make one with: xcrun notarytool store-credentials typesong-notary --apple-id <you> --team-id <team>"
  echo "    Notary:   keychain profile \"$PROFILE\""
else
  echo "    Notary:   skipped, nothing is sent to Apple's notary"
fi

if (( CHECK_ONLY )); then echo "READY: everything needed for $TAG is in place. Run without --check to build."; exit 0; fi

OUT="build/release"; APP="build/Typesong.app"
(( NOTARIZE )) || OUT="build/release-test"   # a rehearsal never touches a finished release
DMG="$OUT/Typesong-$VERSION.dmg"
rm -rf "$OUT"; mkdir -p "$OUT"

# Submits a file and waits; on rejection prints Apple's reasons before stopping.
notarize() {
  local file="$1" log="$2" id
  xcrun notarytool submit "$file" --keychain-profile "$PROFILE" --wait | tee "$log" || true
  if ! grep -q "status: Accepted" "$log"; then
    id="$(sed -n 's/^ *id: *\([0-9a-f-]*\).*/\1/p' "$log" | head -1)"
    [[ -n "$id" ]] && xcrun notarytool log "$id" --keychain-profile "$PROFILE" "$log.json" >/dev/null 2>&1 && cat "$log.json" >&2
    fail "Apple rejected $(basename "$file"). Its reasons are above and in $log.json"
  fi
}

# What Apple rejects a submission for, checked before sending one. (macOS's own `syspolicy_check notary-submission`
# can't tell: it gives every app that isn't notarized yet the same error, broken or not.)
notary_ready() {
  local info="$(codesign -dvvv "$1" 2>&1)"
  codesign --verify --deep --strict "$1" || fail "The app's signature does not verify."
  [[ "$info" == *flags=*runtime* ]] || fail "The app was signed without the hardened runtime."
  [[ "$(codesign -d --entitlements - --xml "$1" 2>/dev/null)" != *get-task-allow* ]] || fail "The app is signed as a debug build (get-task-allow)."
  if (( ADHOC )); then echo "    Signature, hardened runtime: good. Not checked, needs the certificate: Developer ID, timestamp."; return; fi
  [[ "$info" == *"Authority=Developer ID Application:"* ]] || fail "The app is not signed with a Developer ID certificate."
  [[ "$info" == *$'\n'"Timestamp="* ]] || fail "The app's signature has no secure timestamp."
  [[ "$(spctl --assess --type execute --verbose=2 "$1" 2>&1 || true)" == *"source=Unnotarized Developer ID"* ]] || fail "Gatekeeper objects to more than the missing notarization: spctl --assess -vv \"$1\""
  echo "    Developer ID, timestamp, hardened runtime: good. Gatekeeper's only objection is the missing notarization."
}

cdhashes() { local a; for a in arm64 x86_64; do echo "$a:$(codesign -dvvv --arch $a "$1" 2>&1 | sed -n 's/^CDHash=//p')"; done | paste -sd ' ' -; }

# Opens the DMG the way a person would and checks the app inside it, not the one it was made from.
check_dmg() {
  local mnt="$(mktemp -d)" home="$(mktemp -d)" out
  local app="$mnt/Typesong.app" bin="$mnt/Typesong.app/Contents/MacOS/Typesong"
  hdiutil verify -quiet "$DMG" || fail "The DMG is damaged."
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$DMG" || fail "The DMG does not open."
  trap "hdiutil detach -quiet -force '$mnt' || true; rm -rf '$home'" EXIT   # zsh runs this when the function ends, or on a stop
  [[ "$(ls "$mnt" | paste -sd ' ' -)" == "Applications Typesong.app" ]] || fail "The DMG should hold only Typesong and the Applications shortcut."
  [[ "$(readlink "$mnt/Applications")" == /Applications ]] || fail "The DMG's Applications shortcut is wrong."
  codesign --verify --deep --strict "$app" || fail "The signature of the app in the DMG does not verify."
  [[ "$(cdhashes "$app")" == "$(cdhashes "$APP")" ]] || fail "The app in the DMG is not the one that was built."
  out="$(echo '{}' | "$bin" --hook)" && [[ -z "$out" ]] || fail "The app's hook mode should exit quietly."
  # Connect Claude Code from the DMG, with an empty folder as the home folder: the hook must never point into the
  # DMG. It uses the Typesong installed on this Mac if there is one, and otherwise asks for the app to be moved.
  if out="$(CFFIXED_USER_HOME="$home" "$bin" --connect-claude)"; then
    [[ "$out" == 'connected: "/Applications/Typesong.app/Contents/MacOS/Typesong" --hook' ]] || fail "Run from the DMG, Connect Claude Code said: $out"
    grep -qF '\"/Applications/Typesong.app/' "$home/.claude/settings.json" || fail "Connect Claude Code did not write the installed path."
  else
    [[ "$out" == *"drag it into Applications"* && ! -e "$home/.claude" ]] || fail "Run from the DMG, Connect Claude Code said: $out"
  fi
  echo "    Connect Claude Code, run from the DMG: $out"
}

echo "==> Running the tests"
swift test > "$OUT/tests.txt" 2>&1 || { grep -E "error:" "$OUT/tests.txt" >&2 || tail -20 "$OUT/tests.txt" >&2; fail "The tests did not pass. See $OUT/tests.txt"; }
grep "Executed [1-9]" "$OUT/tests.txt" | tail -1 | grep . || fail "No tests ran. See $OUT/tests.txt"

echo "==> Building $VERSION for Apple Silicon and Intel"
rm -rf .build/dmg
BUILD_NUMBER="$(TZ=UTC git show -s --format=%cd --date=format-local:%Y%m%d%H%M HEAD)"
TIMESTAMP=1; (( ADHOC )) && TIMESTAMP=""   # an ad hoc signature can't carry Apple's timestamp
TYPESONG_SIGN_IDENTITY="$IDENTITY" TYPESONG_TIMESTAMP="$TIMESTAMP" TYPESONG_VERSION="$VERSION" TYPESONG_UNIVERSAL=1 \
  TYPESONG_BUILD_NUMBER="$BUILD_NUMBER" TYPESONG_BUILD_PATH=.build/dmg scripts/build.sh
ARCHS="$(lipo -archs "$APP/Contents/MacOS/Typesong")"
[[ "$ARCHS" == *x86_64* ]] || fail "The build is missing the Intel half."
[[ "$ARCHS" == *arm64* ]] || fail "The build is missing the Apple Silicon half."
[[ "$(plutil -extract CFBundleShortVersionString raw "$APP/Contents/Info.plist")" == "$VERSION" ]] || fail "The app's version is not $VERSION."
echo "==> Checking what Apple's notary insists on"
notary_ready "$APP"

if (( NOTARIZE )); then
  echo "==> Notarizing the app"
  ditto -c -k --keepParent "$APP" "$OUT/app.zip"
  notarize "$OUT/app.zip" "$OUT/notary-app.txt"
  xcrun stapler staple "$APP"
  rm "$OUT/app.zip"
fi

echo "==> Packing the DMG"
STAGE="$(mktemp -d)"; ditto "$APP" "$STAGE/Typesong.app"; ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Typesong" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
codesign --force ${TIMESTAMP:+--timestamp} --sign "$IDENTITY" "$DMG"
codesign --verify --strict "$DMG"

if (( NOTARIZE )); then
  echo "==> Notarizing the DMG"
  notarize "$DMG" "$OUT/notary-dmg.txt"
  xcrun stapler staple "$DMG"

  echo "==> Checking it the way a stranger's Mac will"
  spctl --assess --type execute --verbose=2 "$APP" 2>&1 | tee "$OUT/spctl-app.txt" || true
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG" 2>&1 | tee "$OUT/spctl-dmg.txt" || true
  grep -q "accepted" "$OUT/spctl-app.txt" || fail "Gatekeeper does not accept the app."
  grep -q "accepted" "$OUT/spctl-dmg.txt" || fail "Gatekeeper does not accept the DMG."
  xcrun stapler validate "$DMG"
fi

echo "==> Opening the DMG and checking the app inside"
check_dmg
(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" | tee "$(basename "$DMG").sha256")

{
  echo "version=$VERSION build=$BUILD_NUMBER source=${HEAD_SHA:0:7}${CHANGES:++changes} archs=$ARCHS"
  echo "signed=$IDENTITY notary_profile=${PROFILE:-none (not notarized)}"
  echo "xcode=$(xcodebuild -version | paste -sd ' ' -)"
  echo "cdhash=$(cdhashes "$APP")"
  if (( NOTARIZE )); then
    echo "app=$(head -1 "$OUT/spctl-app.txt")"
    echo "dmg=$(head -1 "$OUT/spctl-dmg.txt")"
  fi
  echo "sha256=$(cut -d' ' -f1 "$DMG.sha256") size=$(stat -f %z "$DMG")"
} | tee "$OUT/RESULT.txt"
if (( ! NOTARIZE )); then echo "REHEARSAL OK: $DMG passed every check short of Apple's notary. It is not for release."; exit 0; fi
echo "Ready: $DMG"
echo "To publish it (needs a yes first): gh release upload $TAG \"$DMG\" \"$DMG.sha256\" --repo roybogs/typesong"
