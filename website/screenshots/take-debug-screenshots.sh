#!/bin/bash
# Takes the pictures of the Debug build, the version of the app for developers, for the hidden page
# of the website: its icon, and its main window in Romanian. They go to website/site/images. In
# English that window is the same as the one from take-screenshots.sh. This script also takes a
# picture of the live log. The page has a copy of that made of text, so that picture is for you:
# compare it with website/site/index.html. Run this again whenever
# one of those looks different:
#
#     website/screenshots/take-debug-screenshots.sh
#
# It works like take-screenshots.sh, which takes the other pictures: a separate demo app with
# made-up windows, built from a temporary copy of the code and deleted at the end. Windows appear a
# few times in about forty seconds and take the keyboard, so don't type or click until it is done.

# Stop at the first thing that goes wrong, instead of carrying on with a half-finished result.
set -euo pipefail

# The folder of the project, two folders up from this file.
project="$(cd "$(dirname "$0")/../.." && pwd)"

# The demo has its own official name, so macOS keeps its settings apart from the real app's.
demo_id="com.eduard-co.resize-windows.debug-demo"

# A new temporary folder for the copy of the code, the demo app and the pictures.
work="$(mktemp -d "${TMPDIR:-/tmp}/resize-windows-demo.XXXXXX")"
app="$work/build/Build/Products/Debug/Resize Windows Dev.app"
demo_pid=""

# Cleans up. "trap" runs this when the script ends, also after a mistake or Control-C.
clean_up() {
    # Quit the demo if it still runs. Its process id is the number macOS gave to this one program,
    # so no other app can be hit.
    if [[ -n "$demo_pid" ]]; then kill "$demo_pid" 2>/dev/null || true; fi

    # Make macOS forget the demo app and its settings, then delete everything.
    local launch_services="/System/Library/Frameworks/CoreServices.framework/Frameworks"
    launch_services+="/LaunchServices.framework/Support/lsregister"
    "$launch_services" -u "$app" >/dev/null 2>&1 || true
    defaults delete "$demo_id" >/dev/null 2>&1 || true

    # macOS can leave an empty settings file and a note about the demo's windows behind. The first
    # one appears a moment later, so wait for it.
    sleep 2
    rm -f "$HOME/Library/Preferences/$demo_id.plist"
    rm -rf "${TMPDIR:-/tmp}/$demo_id.savedState"
    rm -rf "$work"
}
trap clean_up EXIT

# Shows what went wrong and stops: fail LOG WORDS. It shows the lines of the log that contain the
# words, or else the end of the log.
fail() {
    grep "$2" "$1" >&2 || tail -30 "$1" >&2
    exit 1
}

# Changes a piece of the copied code, everywhere in one file: change FILE OLD NEW.
# If the old text isn't there at all, the app has changed and this script must change too.
change() {
    if ! OLD="$2" NEW="$3" perl -0777 -i -pe '
        s/\Q$ENV{OLD}\E/$ENV{NEW}/g or exit 1;
    ' "$work/code/Resize Windows/$1"; then
        echo "The demo no longer fits the app. \"Resize Windows/$1\" should contain: $2" >&2
        echo "Update the changes in website/screenshots/take-debug-screenshots.sh." >&2
        exit 1
    fi
}

echo "Copying the code…"
mkdir "$work/code" "$work/images"
for folder in "Resize Windows" "Resize Windows.xcodeproj" "Resize WindowsTests" \
    "Safari Extension"; do
    cp -R "$project/$folder" "$work/code/"
done
cp "$project/website/screenshots/"Demo*.swift "$work/code/Resize Windows/"

# Use the made-up windows, and start taking pictures when the live log starts.
change MyApp.swift 'real: AccessibilityWindowManager()' 'real: DemoDebugWindowManager()'
change MyApp.swift \
    'DebugLog.shared.start()' \
    'DebugLog.shared.start(); DemoPhotographer.startDebug(model: model)'

# The made-up windows belong to no running app, so take the icons from the apps on the disk.
change Views/WindowListView.swift \
    'NSRunningApplication(processIdentifier: processID)?.icon' \
    'DemoWindowManager.icon(for: processID)'

# Start with a size highlighted, as if the pointer were on it, and ignore the real pointer.
change Views/ResolutionPickerView.swift \
    '@State private var hovered: Resolution?' \
    '@State private var hovered: Resolution? = DemoPointer.size'
change Views/ResolutionPickerView.swift \
    '.onHover { isInside in' \
    '.onHover { isInside in guard DemoPointer.followsMouse else { return }; '

# Use the made-up display too, so that the names of real monitors can't end up in the Debug menu.
change AppModel.swift \
    'LayoutKeeper(windowManager: windowManager)' \
    'LayoutKeeper(windowManager: windowManager, displays: DemoDebugWindowManager.displays)'

# Act as if the app has its permission, without asking macOS for it.
change Windows/AccessibilityPermission.swift 'AXIsProcessTrusted()' 'true'

# "private" keeps things inside one file. Take it away, so that DemoDebug.swift can use the camera
# in DemoWindows.swift.
change DemoWindows.swift 'private ' ''

# Leave out the Safari extension (the .appex file). Otherwise Safari would list it once more after
# every build. "CODE_SIGN_IDENTITY=-" signs the demo for this Mac only, so no account is needed, and
# without "entitlements", special rights that would need one.
echo "Building the demo app…"
xcodebuild build \
    -project "$work/code/Resize Windows.xcodeproj" -scheme "Resize Windows" \
    -configuration Debug ONLY_ACTIVE_ARCH=YES -derivedDataPath "$work/build" \
    "PRODUCT_BUNDLE_IDENTIFIER=$demo_id" 'EXCLUDED_SOURCE_FILE_NAMES=*.appex' \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS= \
    >"$work/build.log" 2>&1 || fail "$work/build.log" "error:"

# The demo needs the keyboard, so wait until nobody has used the Mac for five seconds, for at most
# a minute. macOS keeps that time in billionths of a second, under the name "HIDIdleTime".
echo "Waiting for a pause in typing and moving the mouse…"
idle_seconds() {
    ioreg -r -d 1 -c IOHIDSystem | awk '/"HIDIdleTime"/ { print int($NF / 1000000000); exit }'
}
waited=0
until (( $(idle_seconds) >= 5 )); do
    if (( waited >= 60 )); then
        echo "The Mac is in use. Run this again when you can leave it alone for a moment." >&2
        exit 1
    fi
    sleep 1
    waited=$((waited + 1))
done

# Start the demo once for each language, and wait until it is done. The words that start with "-" are
# settings for this one run, and nothing is saved: the language, the default blue, no tint from the
# desktop picture, no windows from an earlier run and "Remember windows per display" on.
echo "Taking the pictures. Please don't type or click until this is done…"
for language in en ro; do
    "$app/Contents/MacOS/Resize Windows Dev" \
        -DemoFolder "$work/images" \
        -AppleLanguages "($language)" -AppleLocale en_US \
        -AppleAccentColor 4 -AppleReduceDesktopTinting YES \
        -ApplePersistenceIgnoreState YES -remembersLayouts YES \
        2>"$work/demo.log" &
    demo_pid=$!

    # It quits by itself, and says so if something went wrong.
    result=0
    wait "$demo_pid" || result=$?
    demo_pid=""
    if (( result != 0 )); then fail "$work/demo.log" "The demo app stopped"; fi
done

# Only now replace the old pictures, so a failed run never leaves a mix of old and new ones.
for name in debug-icon debug-main-ro-light debug-main-ro-dark debug-log-light debug-log-dark; do
    if [[ ! -s "$work/images/$name.png" ]]; then
        echo "$name.png is missing" >&2
        exit 1
    fi
done
mkdir -p "$project/website/site/images"
cp "$work/images/debug-icon.png" "$work/images/"debug-main-*.png "$project/website/site/images/"

# The log goes to a temporary folder outside the project, which macOS empties by itself.
to_read="${TMPDIR:-/tmp}/resize-windows-debug-pictures"
mkdir -p "$to_read"
cp "$work/images/"debug-log-*.png "$to_read/"
echo "Done. The pictures are in website/site/images. The log, to compare with, is in $to_read."
