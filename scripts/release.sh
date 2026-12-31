#!/bin/bash
# Releases both platforms from this Mac.
#
#   scripts/release.sh check 1.2.0     Runs every check. Publishes nothing.
#   scripts/release.sh publish 1.2.0   Runs the same checks, asks to confirm, then releases.
#
# `publish` uploads the Android library to Maven Central, pushes the tag (which releases the Swift package)
# and drafts the GitHub release from CHANGELOG.md, in that order: if the upload fails, nothing is tagged.
#
# `publish` needs, in ~/.gradle/gradle.properties (never in this repository):
#   mavenCentralUsername, mavenCentralPassword   A user token from central.sonatype.com
#   signing.gnupg.keyName                        The ID of your GPG key; gpg itself keeps the key
set -euo pipefail

fail() { echo "error: $*" >&2; exit 1; }
usage() { fail "usage: scripts/release.sh check|publish x.y.z"; }

[ $# -eq 2 ] || usage
mode=$1 version=$2
case "$mode" in check | publish) ;; *) usage ;; esac
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage

cd "$(dirname "$0")/.."
logs=$(mktemp -d)
user_properties="${GRADLE_USER_HOME:-$HOME/.gradle}/gradle.properties"

# Android Studio's Java, unless there is another.
if [ -z "${JAVA_HOME:-}" ] && ! /usr/libexec/java_home >/dev/null 2>&1; then
  export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
  [ -x "$JAVA_HOME/bin/java" ] || fail "no Java found; install Android Studio or set JAVA_HOME."
fi

property() { sed -n "s/^[[:space:]]*$1[[:space:]]*[=:][[:space:]]*//p" "$user_properties" 2>/dev/null | tail -n 1; }

# The changelog section for this version, without its heading.
notes() {
  awk -v tag="$version" '
    index($0, "## [" tag "]") == 1 { found = 1; next }
    found && /^## \[/ { exit }
    found && /^\[[^]]+\]: / { exit }
    found { print }
  ' CHANGELOG.md
}

check_versions() {
  local android
  android=$(sed -n 's/^VERSION_NAME=//p' Android/gradle.properties)
  [ "$android" = "$version" ] || fail "Android/gradle.properties has VERSION_NAME=$android, not $version."
  notes | grep -q '[^[:space:]]' || fail "CHANGELOG.md has no '## [$version]' section with notes in it."
}

# What only matters when publishing. Checked before the tests, so a missing key doesn't cost a full run.
check_ready_to_publish() {
  local key name head
  grep -qE "^## \[${version//./\\.}\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$" CHANGELOG.md ||
    fail "the $version heading in CHANGELOG.md needs a date, such as '## [$version] - $(date +%F)'."
  [ "$(git branch --show-current)" = main ] || fail "switch to main first."
  [ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first."
  git fetch --quiet origin main
  head=$(git rev-parse HEAD)
  [ "$head" = "$(git rev-parse origin/main)" ] || fail "main and origin/main differ; push or pull first."
  ! git rev-parse -q --verify "refs/tags/$version" >/dev/null || fail "tag $version already exists here."
  [ -z "$(git ls-remote --tags origin "refs/tags/$version")" ] || fail "tag $version already exists on GitHub."

  for name in mavenCentralUsername mavenCentralPassword signing.gnupg.keyName; do
    [ -n "$(property "$name")" ] || fail "$name is missing from $user_properties."
  done
  command -v gpg >/dev/null || fail "gpg is missing; run: brew install gnupg"
  gh auth status >/dev/null 2>&1 || fail "sign in to GitHub first; run: gh auth login"

  # Also has gpg remember the passphrase, since Gradle can't ask for it.
  unlock_key
}

unlock_key() {
  GPG_TTY=$(tty || true)
  export GPG_TTY
  echo test | gpg --local-user "$(property signing.gnupg.keyName)" --armor --detach-sign >/dev/null ||
    fail "gpg couldn't sign with the key in signing.gnupg.keyName."
}

check_ios() {
  swift test
  for destination in \
    'generic/platform=iOS' \
    'generic/platform=iOS Simulator' \
    'generic/platform=macOS,variant=Mac Catalyst' \
    'generic/platform=tvOS'; do
    echo "Building for $destination"
    xcodebuild build -scheme HapticEngine -destination "$destination" -derivedDataPath "$logs/DerivedData" -quiet
  done
}

check_android() {
  cd Android
  ./gradlew check :hapticengine:assembleRelease
}

run_checks() {
  local ios android failed=0
  echo "Checking both platforms. Logs: $logs"
  # Separate shells: `set -e` is ignored inside a function whose result is tested.
  (set -e; check_ios) >"$logs/ios.log" 2>&1 & ios=$!
  (set -e; check_android) >"$logs/android.log" 2>&1 & android=$!
  wait "$ios" && echo "iOS: passed" || { failed=1; echo "iOS: FAILED"; tail -n 30 "$logs/ios.log"; }
  wait "$android" && echo "Android: passed" || { failed=1; echo "Android: FAILED"; tail -n 30 "$logs/android.log"; }
  rm -rf "$logs/DerivedData"
  [ "$failed" -eq 0 ] || fail "checks failed; nothing was published."
}

check_versions
[ "$mode" = check ] || check_ready_to_publish
run_checks

if [ "$mode" = check ]; then
  echo "Ready: $version passes every check. Nothing was published."
  exit 0
fi

echo
echo "This uploads io.github.mjn2max:hapticengine:$version to Maven Central, then pushes the tag $version,"
echo "which releases the Swift package at $(git rev-parse --short HEAD). A released version can't be changed."
read -r -p "Type $version to release: " answer
[ "$answer" = "$version" ] || fail "stopped; nothing was published."

[ -z "$(git status --porcelain)" ] || fail "files changed during the checks; nothing was published."
unlock_key
(cd Android && ./gradlew :hapticengine:publishToMavenCentral --no-configuration-cache) ||
  fail "the upload failed, so nothing was tagged. Look for a partial deployment at central.sonatype.com."

git tag "$version"
git push origin "refs/tags/$version" ||
  fail "Android is uploaded but the tag isn't pushed. Don't run this again; run: git push origin refs/tags/$version"

notes >"$logs/notes.md"
gh release create "$version" --verify-tag --title "$version" --notes-file "$logs/notes.md" --draft ||
  fail "both platforms are uploaded, but there is no GitHub release. Create it from the notes in $logs/notes.md"

echo
echo "Two steps left:"
echo "  1. Release the deployment at https://central.sonatype.com/publishing/deployments"
echo "  2. Then publish the draft GitHub release"
