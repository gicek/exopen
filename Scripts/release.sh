#!/bin/zsh
# Builds Exopen for distribution. Run it through make, which runs make test first:
#
#   make release   # Scripts/release.sh release: Developer ID–signed app and zip, not notarized
#                  #   -> build/release/Exopen.app, Exopen-<version>-unnotarized.zip
#   make dist      # Scripts/release.sh dist: the above, then notarized and stapled
#                  #   -> build/dist/Exopen-<version>.zip
#
# Each output folder gets BUILD_INFO (version, commit, Xcode, signing, notarization) and SHA256SUMS.
# Intermediates (archive, export, DerivedData) go to build/intermediates and are rebuilt every run.
#
# Needs, and checks before building:
# - Xcode and XcodeGen
# - a Developer ID Application certificate for the team in Config/Exopen.local.xcconfig
# - dist: a notarytool keychain profile, from NOTARY_PROFILE in the environment, else in
#   Config/Exopen.local.xcconfig, else "Exopen":
#     xcrun notarytool store-credentials Exopen --apple-id <apple-id> --team-id <team-id>
set -euo pipefail

root=${0:A:h:h}
cd "$root"
mode=${1:-}
case $mode in
  release) notarize=false ;;
  dist) notarize=true ;;
  *) echo "usage: Scripts/release.sh release|dist" >&2; exit 2 ;;
esac

fail() { echo "error: $*" >&2; exit 1; }
step() { echo "==> $*"; }
need() { command -v "$1" >/dev/null || fail "$1 is missing; $2"; }

# Same default as the Makefile: Xcode, even when xcode-select points at the Command Line Tools.
if [[ -z ${DEVELOPER_DIR:-} ]]; then
  DEVELOPER_DIR=$(xcode-select -p 2>/dev/null || true)
  [[ -z $DEVELOPER_DIR || $DEVELOPER_DIR == *CommandLineTools* ]] \
    && DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
export DEVELOPER_DIR
[[ -x $DEVELOPER_DIR/usr/bin/xcodebuild ]] \
  || fail "Xcode not found at $DEVELOPER_DIR; install it or set DEVELOPER_DIR."

release_dir=$root/build/release
dist_dir=$root/build/dist
work=$root/build/intermediates
archive=$work/Exopen.xcarchive
export_dir=$work/export
xcodebuild=(xcodebuild -project Exopen.xcodeproj -scheme Exopen -configuration Release)

# --- Preflight: everything that can fail is checked before the slow build. ---

step "Checking prerequisites"
need xcodegen "brew install xcodegen"
xcodegen generate --quiet
settings=$("${xcodebuild[@]}" -showBuildSettings 2>/dev/null)
setting() { awk -v key="$1" '$1 == key { print $3; exit }' <<< "$settings"; }
version=$(setting MARKETING_VERSION)
build=$(setting CURRENT_PROJECT_VERSION)
team=$(setting DEVELOPMENT_TEAM)
profile=${NOTARY_PROFILE:-$(setting NOTARY_PROFILE)}
profile=${profile:-Exopen}
[[ -n $version && -n $build ]] || fail "Could not read the version from the build settings."
[[ -n $team ]] || fail "Developer ID signing is not configured; see Config/Exopen.local.xcconfig.example."
identities=$(security find-identity -v -p codesigning)
[[ $identities == *"Developer ID Application: "*"($team)"* ]] \
  || fail "No Developer ID Application certificate for team $team in the keychain."
if $notarize; then
  xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 \
    || fail "notarytool profile \"$profile\" is missing or invalid:
  xcrun notarytool store-credentials $profile --apple-id <apple-id> --team-id $team"
fi

# The source state, recorded before building so BUILD_INFO describes what was built.
commit=$(git rev-parse HEAD 2>/dev/null || echo none)
dirty=$([[ -n $(git status --porcelain 2>/dev/null) ]] && echo yes || echo no)
xcode=$(xcodebuild -version | paste -sd ' ' -)
built_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)

# write_info <dir> <notarized> <files...>: BUILD_INFO and SHA256SUMS for one output folder.
write_info() {
  local dir=$1 notarized=$2; shift 2
  cat > "$dir/BUILD_INFO" <<INFO
PRODUCT=Exopen
VERSION=$version
BUILD=$build
COMMIT=$commit
DIRTY=$dirty
BUILT_AT=$built_at
XCODE=$xcode
ARCHS=$(lipo -archs "$app/Contents/MacOS/Exopen")
SIGNED_BY=$identity
NOTARIZED=$notarized
INFO
  (cd "$dir" && shasum -a 256 "$@" > SHA256SUMS)
}

# Every copy of the app gets registered with Launch Services, and the exopen:// scheme and the Finder
# extension follow whichever copy macOS picks. Old copies are unregistered before they are deleted, and
# the intermediates when the script exits.
"$root/Scripts/unregister_apps.sh" "$work" "$release_dir" "$dist_dir"
rm -rf "$work" "$release_dir"
mkdir -p "$work" "$release_dir"
trap '"$root/Scripts/unregister_apps.sh" "$work"' EXIT

# --- Release: Developer ID–signed app and zip in build/release ---

step "Archiving Exopen $version ($build)"
"${xcodebuild[@]}" archive -destination "generic/platform=macOS" -archivePath "$archive" \
  -derivedDataPath "$work/DerivedData" -quiet

step "Exporting with Developer ID"
cat > "$work/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>developer-id</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
  <key>teamID</key><string>$team</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export_dir" \
  -exportOptionsPlist "$work/ExportOptions.plist" -quiet
app=$release_dir/Exopen.app
mv "$export_dir/Exopen.app" "$app"

step "Checking the signatures"
# Output is captured before matching: with pipefail, `codesign | grep -q` can fail on SIGPIPE.
codesign --verify --deep --strict "$app"
nested=("$app" "$app/Contents/PlugIns/ExopenFinderExtension.appex")
for bundle in $nested; do
  [[ -d $bundle ]] || fail "${bundle#$app/} is missing from the app."
  details=$(codesign -dvv "$bundle" 2>&1)
  [[ $details == *"flags="*"runtime"* ]] || fail "${bundle:t}: hardened runtime is missing."
  [[ $details == *$'\nTimestamp='* ]] || fail "${bundle:t}: secure timestamp is missing."
  [[ $'\n'$details$'\n' == *$'\nTeamIdentifier='"$team"$'\n'* ]] || fail "${bundle:t} is not signed by team $team."
  entitlements=$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null)
  [[ $entitlements != *get-task-allow* ]] || fail "${bundle:t}: the get-task-allow entitlement must not ship."
done
# The app group must carry the team prefix, or the Finder extension can't share settings with the app.
group=$(/usr/libexec/PlistBuddy -c "Print :ExopenAppGroup" "$app/Contents/Info.plist")
[[ $group == "$team.com.gicek.exopen" ]] || fail "Unexpected app group \"$group\"."
details=$(codesign -dvv "$app" 2>&1)
identity=$(sed -n '/^Authority=/{s///p;q;}' <<< "$details")

# Named as unnotarized, so it is never mistaken for the zip in build/dist.
ditto -c -k --keepParent "$app" "$release_dir/Exopen-$version-unnotarized.zip"
write_info "$release_dir" no "Exopen-$version-unnotarized.zip"

if ! $notarize; then
  step "Exopen $version ($build): signed, not notarized"
  echo "    $release_dir"
  sed 's/^/    /' "$release_dir/SHA256SUMS"
  exit 0
fi

# --- Dist: notarized, stapled zip in build/dist ---

rm -rf "$dist_dir"
mkdir -p "$dist_dir"
zip=$dist_dir/Exopen-$version.zip

step "Notarizing (profile: $profile; this usually takes a few minutes)"
result=$(xcrun notarytool submit "$release_dir/Exopen-$version-unnotarized.zip" \
  --keychain-profile "$profile" --wait --output-format json)
submission=$(plutil -extract id raw - <<< "$result")
notary_status=$(plutil -extract status raw - <<< "$result")
if [[ $notary_status != Accepted ]]; then
  xcrun notarytool log "$submission" --keychain-profile "$profile" >&2 || true
  fail "Notarization finished with status \"$notary_status\" (submission $submission)."
fi

# A zip can't be stapled; the ticket goes into the app, which is then zipped again.
xcrun stapler staple -q "$app"
spctl -a -t exec "$app"
ditto -c -k --keepParent "$app" "$zip"
write_info "$dist_dir" "yes (submission $submission)" "${zip:t}"

step "Exopen $version ($build): signed and notarized"
echo "    $dist_dir"
sed 's/^/    /' "$dist_dir/SHA256SUMS"
