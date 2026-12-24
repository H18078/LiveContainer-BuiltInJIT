#!/bin/bash
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Builds StikJIT (MPL-2.0, github.com/StikDebug/StikJIT) as
# Frameworks/StikJIT.xcframework, which only the JIT helper extension links.
#
# Built from the pinned release's source with Scripts/stikjit-address.patch:
# 2.0.1 sends the address of each page it blesses as 9 hex digits, which cuts a
# region above 64 GiB -- where debugserver's `_M` puts a 1-1.5 GiB one on some
# devices (iPads) -- down to another address. Its pages are never blessed, and
# an app that asks for one (Henge) fails the self-test on the region. Upstream
# has no fix (main and 2.0.1, checked 2026-12-25); the patch is a few lines of
# Sources/ScriptRunner.swift.
#
#     ./Scripts/fetch-stikjit.sh
#
# Needs macOS with Xcode and xcodegen (brew install xcodegen).
set -euo pipefail

VERSION=2.0.1
# The suffix names the patch set; change it whenever stikjit-address.patch changes
# (the GitHub Actions cache key includes the patch file's hash as well).
PATCHED="$VERSION-p3"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$REPO/Frameworks"
if [ "$(cat "$DEST/StikJIT.version" 2>/dev/null)" = "$PATCHED" ] && [ -d "$DEST/StikJIT.xcframework" ]; then
    echo "StikJIT $PATCHED already in Frameworks/"
    exit 0
fi

command -v xcodegen >/dev/null 2>&1 || { echo "xcodegen is needed to build StikJIT from source: brew install xcodegen" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

git clone --quiet --depth 1 --branch "$VERSION" https://github.com/StikDebug/StikJIT.git "$WORK/StikJIT"
git -C "$WORK/StikJIT" apply "$REPO/Scripts/stikjit-address.patch"

cd "$WORK/StikJIT"
xcodegen generate > "$WORK/xcodegen.log" 2>&1 || { cat "$WORK/xcodegen.log" >&2; exit 1; }
# Built without library evolution, i.e. as a binary Swift module for the Xcode
# that builds LiveContainer too. With it (what StikJIT's own release uses, built
# by Xcode 27), Xcode 26.6's generated interface spells the module's types
# StikJIT.DDIPaths, and its importer reads StikJIT as the enum of that name
# (the module and the enum are both StikJIT) and rejects the dependency:
# "'DDIPaths' is not a member type of enum 'StikJIT.StikJIT'". Swift 6.4
# (Xcode 27) writes StikJIT::DDIPaths instead; there is no Xcode 27 on the
# macos-26 runner.
xcodebuild archive -project StikJIT.xcodeproj -scheme StikJIT -configuration Release \
    -sdk iphoneos -destination 'generic/platform=iOS' \
    -archivePath "$WORK/build/StikJIT" \
    BUILD_LIBRARY_FOR_DISTRIBUTION=NO CODE_SIGNING_ALLOWED=NO -quiet > "$WORK/xcodebuild.log" 2>&1 \
    || { echo "xcodebuild failed:" >&2; tail -n 80 "$WORK/xcodebuild.log" >&2; exit 1; }
FRAMEWORK="$WORK/build/StikJIT.xcarchive/Products/Library/Frameworks/StikJIT.framework"
[ -d "$FRAMEWORK" ] || { echo "no StikJIT.framework in the archive" >&2; exit 1; }

# Placed by hand where the project looks for it, instead of through
# `xcodebuild -create-xcframework`: that refuses a framework whose .swiftmodule
# has no .swiftinterface ("No 'swiftinterface' files found within ..."), which
# is what a framework built without library evolution has. Only ios-arm64 is
# needed (the helper links it with -F .../ios-arm64 and copies the framework in
# its Embed StikJIT phase), and Xcode never reads the xcframework wrapper.
mkdir -p "$DEST/StikJIT.xcframework/ios-arm64"
rm -rf "$DEST/StikJIT.xcframework"
mkdir -p "$DEST/StikJIT.xcframework/ios-arm64"
ditto "$FRAMEWORK" "$DEST/StikJIT.xcframework/ios-arm64/StikJIT.framework"
echo "$PATCHED" > "$DEST/StikJIT.version"
echo "StikJIT $PATCHED in Frameworks/"
