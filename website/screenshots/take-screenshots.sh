#!/bin/bash
# Takes the pictures of the app for the website and puts them in website/site/images. Run it again
# whenever the app looks different:
#
#     website/screenshots/take-screenshots.sh
#
# It never uses your real windows or your copy of the app. It builds a separate demo app from a
# temporary copy of the code, with made-up windows, and deletes both at the end. A few windows appear
# for about fifteen seconds and take the keyboard, so don't type or click until they are gone.

# Stop at the first thing that goes wrong, instead of carrying on with a half-finished result.
set -euo pipefail

# The folder of the project, two folders up from this file.
project="$(cd "$(dirname "$0")/../.." && pwd)"

# The demo has its own official name, so macOS keeps its settings apart from the real app's.
demo_id="com.eduard-co.resize-windows.demo"

# A new temporary folder for the copy of the code, the demo app and the pictures.
work="$(mktemp -d "${TMPDIR:-/tmp}/resize-windows-demo.XXXXXX")"
app="$work/build/Build/Products/Release/Resize Windows.app"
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

# Changes a piece of the copied code, everywhere in one file: change FILE OLD NEW.
# If the old text isn't there at all, the app has changed and this script must change too.
change() {
    if ! OLD="$2" NEW="$3" perl -0777 -i -pe '
        s/\Q$ENV{OLD}\E/$ENV{NEW}/g or exit 1;
    ' "$work/code/Resize Windows/$1"; then
        echo "The demo no longer fits the app. \"Resize Windows/$1\" should contain: $2" >&2
        echo "Update the changes in website/screenshots/take-screenshots.sh." >&2
        exit 1
    fi
}

echo "Copying the code…"
mkdir "$work/code" "$work/images"
for folder in "Resize Windows" "Resize Windows.xcodeproj" "Resize WindowsTests" \
    "Safari Extension"; do
    cp -R "$project/$folder" "$work/code/"
done
cp "$project/website/screenshots/DemoWindows.swift" "$work/code/Resize Windows/"

# Use the made-up windows, and start taking pictures instead of adding an icon to the menu bar.
change MyApp.swift \
    '= AppModel()' \
    '= AppModel(windowManager: DemoWindowManager())'
change MyApp.swift \
    'menuBar = MenuBarController(
            model: model,
            openApp: { [weak self] in self?.openMainWindow() },
            openSettings: { [weak self] in self?.openSettings() })' \
    'DemoPhotographer.start(model: model)'

# Act as if the app has its permission and opens at login, without asking macOS for either.
change Windows/AccessibilityPermission.swift 'AXIsProcessTrusted()' 'true'
change LoginItem.swift 'SMAppService.mainApp.status == .enabled' 'true'

# The made-up windows belong to no running app, so take the icons from the apps on the disk.
change Views/WindowListView.swift \
    'NSRunningApplication(processIdentifier: processID)?.icon' \
    'DemoWindowManager.icon(for: processID)'

# Start with a size and a row highlighted, as if the pointer were on them.
change Views/ResolutionPickerView.swift \
    '@State private var hovered: Resolution?' \
    '@State private var hovered: Resolution? = DemoPointer.size'
change Views/MenuBarPopup.swift \
    '@State private var hovered: Resolution?' \
    '@State private var hovered: Resolution? = DemoPointer.size'
change Views/MenuBarPopup.swift \
    '.onHover { isHovered = $0 }' \
    '.onAppear { isHovered = window.title == DemoPointer.row }'

# Ignore the real pointer, which may be resting right where the demo's window opens.
for file in Views/ResolutionPickerView.swift Views/MenuBarPopup.swift; do
    change "$file" \
        '.onHover { isInside in' \
        '.onHover { isInside in guard DemoPointer.followsMouse else { return }; '
done

# Leave out the Safari extension (the .appex file). Otherwise Safari would list it once more after
# every build. "Release" is the app as people get it, not the version for developers.
# The parts for developers are named too, because this list replaces the project's own.
# "CODE_SIGN_IDENTITY=-" signs the demo for this Mac only, so no account is needed.
# "CODE_SIGN_ENTITLEMENTS=" leaves out the folder shared with the Safari button, which needs one.
echo "Building the demo app…"
if ! xcodebuild build \
    -project "$work/code/Resize Windows.xcodeproj" -scheme "Resize Windows" \
    -configuration Release ONLY_ACTIVE_ARCH=YES -derivedDataPath "$work/build" \
    "PRODUCT_BUNDLE_IDENTIFIER=$demo_id" 'EXCLUDED_SOURCE_FILE_NAMES=*.appex Debug*.swift DebugIcon.icon' \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= CODE_SIGN_ENTITLEMENTS= \
    >"$work/build.log" 2>&1; then
    grep -E "error:" "$work/build.log" >&2 || tail -30 "$work/build.log" >&2
    exit 1
fi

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

# Start the demo. The words after the "\" are settings for this one run, and nothing is saved:
# English, the default blue, no tint from the desktop picture, no windows from an earlier run and
# "Remember windows per display" on.
echo "Taking the pictures. Please don't type or click for about fifteen seconds…"
"$app/Contents/MacOS/Resize Windows" \
    -DemoFolder "$work/images" \
    -AppleLanguages "(en)" -AppleLocale en_US \
    -AppleAccentColor 4 -AppleReduceDesktopTinting YES \
    -ApplePersistenceIgnoreState YES -remembersLayouts YES \
    2>"$work/demo.log" &
demo_pid=$!

# Wait until it is done. It quits by itself, and says so if something went wrong.
if ! wait "$demo_pid"; then
    demo_pid=""
    grep "The demo app stopped" "$work/demo.log" >&2 || tail -20 "$work/demo.log" >&2
    exit 1
fi
demo_pid=""

# Only now replace the old pictures, so a failed run never leaves a mix of old and new ones.
for name in main popup-list popup-window settings-sizes; do
    for look in light dark; do
        if [[ ! -s "$work/images/$name-$look.png" ]]; then
            echo "$name-$look.png is missing" >&2
            exit 1
        fi
    done
done
mkdir -p "$project/website/site/images"
cp "$work/images/"*.png "$project/website/site/images/"
echo "Done. The pictures are in website/site/images."
