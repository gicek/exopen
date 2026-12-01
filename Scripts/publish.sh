#!/bin/zsh
# Publishes build/dist (from make dist) as the GitHub release v<version>: the notarized DMG to install
# from, the zip Sparkle updates from, the appcast and SHA256SUMS. Every copy of Exopen checks the appcast
# of the latest release (SUFeedURL), so publishing a release ships it to users. Run it through make:
#
#   make publish
#
# Before uploading anything it checks that build/dist is notarized, intact and built from HEAD with a
# clean tree, that HEAD is on origin/main, that the version isn't released yet, and that the build number
# (CFBundleVersion, which Sparkle compares) is higher than the published one, and that the release notes
# (docs/release-notes/<version>) are written in every language and in the appcast. The GitHub release
# shows the English notes. Needs gh, signed in with write access to the repository.
set -euo pipefail

root=${0:A:h:h}
cd "$root"
repo=gicek/exopen
feed_url=https://github.com/$repo/releases/latest/download/appcast.xml
dist=$root/build/dist

fail() { echo "error: $*" >&2; exit 1; }
step() { echo "==> $*"; }

command -v gh >/dev/null || fail "gh is missing; brew install gh"
[[ -f $dist/BUILD_INFO ]] || fail "build/dist is empty; run make dist first."
info() { sed -n "s/^$1=//p" "$dist/BUILD_INFO"; }
version=$(info VERSION)
build=$(info BUILD)
commit=$(info COMMIT)
dmg=$dist/Exopen-$version.dmg
zip=$dist/Exopen-$version.zip

step "Checking build/dist"
[[ -f $dmg && -f $zip && -f $dist/appcast.xml ]] \
  || fail "build/dist lacks Exopen-$version.dmg, Exopen-$version.zip or appcast.xml; run make dist."
[[ $(info NOTARIZED) == yes* ]] || fail "build/dist is not notarized."
(cd "$dist" && shasum -a 256 -c -s SHA256SUMS) || fail "build/dist doesn't match its SHA256SUMS."
[[ $(info DIRTY) == no ]] || fail "build/dist was built with uncommitted changes."
[[ $commit == $(git rev-parse HEAD) ]] || fail "build/dist was built from $commit, not HEAD; run make dist again."
missing_notes=$(Scripts/localize_appcast.py --missing "$version")
[[ -z $missing_notes ]] || fail "Release notes for $version are missing, empty or unedited in: $missing_notes" \
  "(docs/release-notes/$version)."
unlocalized=$(Scripts/localize_appcast.py --check "$dist/appcast.xml")
[[ -z $unlocalized ]] || fail "appcast.xml has no release notes in: $unlocalized; run make dist again."
grep -q "<sparkle:version>$build</sparkle:version>" "$dist/appcast.xml" \
  && grep -q "url=\"https://github.com/$repo/releases/download/v$version/${zip:t}\"" "$dist/appcast.xml" \
  || fail "appcast.xml doesn't announce Exopen $version ($build) from the v$version release."

step "Checking GitHub"
git fetch -q origin main
git merge-base --is-ancestor "$commit" origin/main || fail "$commit isn't on origin/main; push it first."
! gh release view "v$version" -R "$repo" >/dev/null 2>&1 \
  || fail "v$version is already released; raise MARKETING_VERSION and CURRENT_PROJECT_VERSION in project.yml."
# No feed yet before the first release.
published=$({ curl -fsSL "$feed_url" 2>/dev/null || true; } \
  | sed -n 's:.*<sparkle\:version>\([0-9]*\)</sparkle\:version>.*:\1:p' | sort -n | tail -1)
if [[ -n $published ]] && (( build <= published )); then
  fail "Build $build isn't higher than the published build $published; raise CURRENT_PROJECT_VERSION."
fi

step "Publishing Exopen $version ($build) as v$version"
gh release create "v$version" "$dmg" "$zip" "$dist/appcast.xml" "$dist/SHA256SUMS" -R "$repo" \
  --target "$commit" --title "Exopen $version" --notes-file "docs/release-notes/$version/en.md" --latest

step "Checking the feed"
curl -fsSL "$feed_url" | grep -q "<sparkle:version>$build</sparkle:version>" \
  || fail "$feed_url doesn't serve build $build yet; check the release on GitHub."
echo "    https://github.com/$repo/releases/tag/v$version"
