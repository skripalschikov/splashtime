#!/bin/bash
set -euo pipefail

if (( $# > 1 )); then
    printf 'Usage: %s [path/to/SplashTime.app]\n' "$0" >&2
    exit 2
fi

project_dir=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
build_dir="$project_dir/build"
mkdir -p "$build_dir"
work_dir=$(mktemp -d "$build_dir/.dmg.XXXXXX")
trap 'rm -rf -- "$work_dir"' EXIT

if (( $# == 1 )); then
    app=$(cd -- "$1" && pwd -P)
else
    if ! xcodebuild -version >/dev/null 2>&1; then
        printf 'Building from source requires Xcode. Pass an existing Release app to package it.\n' >&2
        exit 1
    fi

    xcodebuild -quiet \
        -project "$project_dir/SplashTime.xcodeproj" \
        -scheme SplashTime \
        -configuration Release \
        -destination 'generic/platform=macOS' \
        -derivedDataPath "$work_dir/DerivedData" \
        "CONFIGURATION_BUILD_DIR=$work_dir/Products" \
        'ARCHS=arm64 x86_64' ONLY_ACTIVE_ARCH=NO \
        DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES \
        build
    app="$work_dir/Products/SplashTime.app"
fi

staging_dir="$work_dir/staging"
staged_app="$staging_dir/SplashTime.app"
mkdir "$staging_dir"
ditto --norsrc --noextattr --noacl "$app" "$staged_app"
codesign --verify --strict "$staged_app"

version=$(plutil -extract CFBundleShortVersionString raw "$staged_app/Contents/Info.plist")
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    printf 'Expected a three-part version number in CFBundleShortVersionString.\n' >&2
    exit 1
fi

architectures=" $(lipo -archs "$staged_app/Contents/MacOS/SplashTime") "
if [[ "$architectures" != *' arm64 '* || "$architectures" != *' x86_64 '* ]]; then
    printf 'SplashTime.app must contain both arm64 and x86_64.\n' >&2
    exit 1
fi

find "$staged_app" -type f -exec strings -a {} + > "$work_dir/bundle-strings"
if grep -Eq '/Users/|/(private/)?(tmp|var/folders)/' "$work_dir/bundle-strings"; then
    printf 'The app bundle contains a local path. Rebuild the Release app before packaging.\n' >&2
    exit 1
fi

install -m 644 "$project_dir/LICENSE" "$staging_dir/LICENSE"
ln -s /Applications "$staging_dir/Applications"

name="SplashTime-$version-macOS-universal.dmg"
hdiutil create -quiet -srcfolder "$staging_dir" -fs HFS+ -format UDZO \
    -volname "SplashTime $version" "$work_dir/$name"
hdiutil verify -quiet "$work_dir/$name"
mv -f "$work_dir/$name" "$build_dir/$name"
printf '%s\n' "$build_dir/$name"
