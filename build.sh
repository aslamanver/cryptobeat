#!/bin/bash
# Builds build/CryptoBeat.dmg containing "Install CryptoBeat.pkg".
#
# The installer:
#   - installs CryptoBeat.app to a hidden, Spotlight-excluded folder
#     (not in Applications / Launchpad / Spotlight), either for all users
#     (/Library, needs admin) or for the current user only (~/Library)
#   - registers it as a background agent for the logged-in user, shown with
#     its icon in System Settings > General > Login Items & Extensions >
#     Background App Activity
#   - starts it now, at every login, and after a crash
#
# Uninstall: the trash icon in the app's dropdown (click the price in the menu bar).
#
# Updates: the app installs new GitHub releases itself. It only accepts an
# installer signed with the private key that matches update-public-key.txt.
# With UPDATE_SIGNING_KEY set (GitHub Actions secret), this script also writes
# build/CryptoBeat.pkg + build/CryptoBeat.pkg.sig for the release.
#
# Usage:  ./build.sh                 full build: app, installer, DMG
#         ./build.sh --compile-only  only compile the Swift code (used by CI on commits)
# Needs:  Xcode Command Line Tools. Optional icon.png (1024x1024) next to this script.
#         For the designed DMG window: python3 + internet on the first build
#         (dmgbuild is installed into .build-tools/, which git ignores).
#         Without it, local builds make a plain DMG; GitHub releases fail.
set -euo pipefail

COMPILE_ONLY=false
case "${1:-}" in
    "") ;;
    --compile-only) COMPILE_ONLY=true ;;
    *) echo "Usage: $0 [--compile-only]" >&2; exit 2 ;;
esac

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

APP_NAME="CryptoBeat"
BUNDLE_ID="com.crbeat.CryptoBeat"
VERSION="${VERSION:-2.0}"                 # CI sets it from the tag (v2.1 -> 2.1)
BUILD_NUMBER="$(date +%s)"           # seconds since 1970: unique per build, always increases
MIN_MACOS="13.0"
GUIDE_URL="https://aslamanver.github.io/cryptobeat/"   # opened by README in the DMG
DMGBUILD_VERSION="1.6.5"                               # lays out the DMG window

AGENT_LABEL="$BUNDLE_ID.agent"       # must match agentLabel in CryptoBeat.swift
PKG_ID="$BUNDLE_ID"                  # installer receipt id (pkgutil --pkgs)

# ".noindex" makes Spotlight skip this folder, so the app can't be searched.
# The installer offers two locations:
#   Install for all users:  /Library/Application Support/CryptoBeat.noindex
#   Install for me only:   ~/Library/Application Support/CryptoBeat.noindex
INSTALL_FOLDER="$APP_NAME.noindex"
INSTALL_DIR="/Library/Application Support/$INSTALL_FOLDER"

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

cd "$(dirname "${BASH_SOURCE[0]}")"
SRC_DIR="$PWD"
SOURCE="$SRC_DIR/$APP_NAME.swift"
ICON_SRC="$SRC_DIR/icon.png"
DMG_BACKGROUND_SCRIPT="$SRC_DIR/scripts/dmg-background.swift"
TOOLS="$SRC_DIR/.build-tools"
UPDATE_KEY_FILE="$SRC_DIR/update-public-key.txt"   # public key for update signatures
SIGNING_TOOL="$SRC_DIR/scripts/update-signing.swift"

BUILD="$SRC_DIR/build"
WORK="$BUILD/work"
PAYLOAD="$WORK/payload"
APP="$PAYLOAD/$APP_NAME.app"
SCRIPTS="$WORK/scripts"
RESOURCES="$WORK/resources"
COMPONENT_PKG="$WORK/$APP_NAME-component.pkg"
INSTALLER_PKG_NAME="Install $APP_NAME.pkg"
DMG_STAGING="$WORK/dmg"
DMG="$BUILD/$APP_NAME.dmg"
UPDATE_PKG="$BUILD/$APP_NAME.pkg"          # release asset the app updates from
UPDATE_SIG="$BUILD/$APP_NAME.pkg.sig"

step() { echo "==> $*"; }

# ---------------------------------------------------------------------------
# 1. Requirements
# ---------------------------------------------------------------------------

[[ "$(uname -s)" == Darwin ]] || { echo "Requires macOS." >&2; exit 1; }
[[ -f "$SOURCE" ]] || { echo "Missing source: $SOURCE" >&2; exit 1; }
for tool in swiftc lipo codesign pkgbuild productbuild iconutil sips plutil; do
    command -v "$tool" >/dev/null || {
        echo "Missing '$tool'. Install Xcode Command Line Tools: xcode-select --install" >&2
        exit 1
    }
done

# --compile-only: compile in a temporary folder and stop; build/ is untouched
if $COMPILE_ONLY; then
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    step "Compiling $APP_NAME (arm64 + x86_64)"
    for arch in arm64 x86_64; do
        swiftc -parse-as-library -O -target "$arch-apple-macos$MIN_MACOS" \
            "$SOURCE" -o "$TMP/$APP_NAME-$arch"
    done
    lipo -create "$TMP/$APP_NAME-arm64" "$TMP/$APP_NAME-x86_64" -output "$TMP/$APP_NAME"
    step "Done (compile only, nothing written to build/)"
    exit 0
fi

step "Cleaning"
rm -rf "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" \
         "$APP/Contents/Library/LaunchAgents" \
         "$SCRIPTS" "$RESOURCES" "$DMG_STAGING"

# ---------------------------------------------------------------------------
# 2. Compile (universal: Apple Silicon + Intel)
# ---------------------------------------------------------------------------

step "Compiling $APP_NAME (arm64 + x86_64)"
for arch in arm64 x86_64; do
    swiftc -parse-as-library -O -target "$arch-apple-macos$MIN_MACOS" \
        "$SOURCE" -o "$WORK/$APP_NAME-$arch"
done
lipo -create "$WORK/$APP_NAME-arm64" "$WORK/$APP_NAME-x86_64" \
    -output "$APP/Contents/MacOS/$APP_NAME"

# ---------------------------------------------------------------------------
# 3. App bundle
# ---------------------------------------------------------------------------

step "Creating app bundle"

# Public key the app checks update signatures with. Without it, the app
# doesn't offer updates.
UPDATE_PUBLIC_KEY=""
if [[ -f "$UPDATE_KEY_FILE" ]]; then
    UPDATE_PUBLIC_KEY="$(tr -d '[:space:]' < "$UPDATE_KEY_FILE")"
    [[ "$UPDATE_PUBLIC_KEY" =~ ^[A-Za-z0-9+/]{43}=$ ]] || {
        echo "Invalid public key in $UPDATE_KEY_FILE" >&2; exit 1; }
else
    echo "    (no update-public-key.txt: this build won't offer updates)"
fi

# LSUIElement: menu bar only, no Dock icon, no app menu
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>CryptoBeatUpdateKey</key><string>$UPDATE_PUBLIC_KEY</string>
</dict>
</plist>
EOF
plutil -lint "$APP/Contents/Info.plist" >/dev/null

# Icon
if [[ -f "$ICON_SRC" ]]; then
    ICONSET="$WORK/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for s in 16 32 128 256 512; do
        sips -z $s $s "$ICON_SRC" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
        sips -z $((s*2)) $((s*2)) "$ICON_SRC" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
else
    echo "    (no icon.png found, using default icon)"
fi

# Background agent, registered by the app with SMAppService.agent.
# Embedded in the bundle so macOS shows it with the app's name and icon.
# BundleProgram is relative to the .app.
# KeepAlive/SuccessfulExit=false: restart after a crash; "Quit" (clean exit)
# keeps it closed until the next login.
cat > "$APP/Contents/Library/LaunchAgents/$AGENT_LABEL.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$AGENT_LABEL</string>
    <key>BundleProgram</key><string>Contents/MacOS/$APP_NAME</string>
    <key>AssociatedBundleIdentifiers</key><array><string>$BUNDLE_ID</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>ThrottleInterval</key><integer>10</integer>
    <key>ProcessType</key><string>Interactive</string>
    <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict>
</plist>
EOF
plutil -lint "$APP/Contents/Library/LaunchAgents/$AGENT_LABEL.plist" >/dev/null

# Uninstaller, run by the trash icon in the dropdown: as root for an
# "all users" install, as the user for a "just me" install.
# Argument: uid of the user whose agent should be unregistered.
cat > "$APP/Contents/Resources/uninstall.sh" <<EOF
#!/bin/bash
APP_NAME="$APP_NAME"
INSTALL_FOLDER="$INSTALL_FOLDER"
PKG_ID="$PKG_ID"
EOF
cat >> "$APP/Contents/Resources/uninstall.sh" <<'EOF'
# This script lives in <install dir>/CryptoBeat.app/Contents/Resources
INSTALL_DIR="$(cd "$(dirname "$0")/../../.." && pwd)"
BIN="$INSTALL_DIR/$APP_NAME.app/Contents/MacOS/$APP_NAME"
uid="${1:-$(id -u)}"

# Trace to /tmp (cleared at restart) in case something goes wrong
log="/tmp/cryptobeat-uninstall-$(id -u).log"
if : 2>/dev/null >"$log"; then exec >"$log" 2>&1; set -x; fi

# Safety: only ever delete our own install folder
[[ "$(basename "$INSTALL_DIR")" == "$INSTALL_FOLDER" ]] || {
    echo "Unexpected install location: $INSTALL_DIR"; exit 1; }

# Give the menu bar app a moment to exit
sleep 1

# Unregister the background agent as that user (needs the app, so do it first)
if [[ -x "$BIN" ]]; then
    if [[ $EUID -eq 0 ]]; then
        user="$(id -un "$uid" 2>/dev/null || true)"
        [[ -n "$user" ]] && launchctl asuser "$uid" sudo -u "$user" "$BIN" --unregister
    else
        "$BIN" --unregister
    fi
fi

if [[ $EUID -eq 0 ]]; then
    pkill -x "$APP_NAME"
else
    pkill -u "$EUID" -x "$APP_NAME"
fi

rm -rf "$INSTALL_DIR"

# Installer receipt: system-wide, or in the user's home for "just me"
if [[ "$INSTALL_DIR" == /Library/* ]]; then
    pkgutil --forget "$PKG_ID"
else
    pkgutil --volume "${INSTALL_DIR%/Library/Application Support/*}" --forget "$PKG_ID"
fi
exit 0
EOF
chmod 755 "$APP/Contents/Resources/uninstall.sh"
bash -n "$APP/Contents/Resources/uninstall.sh"

# Updater, started by the app (detached) after it downloaded an update and
# checked its signature: as root for an "all users" install (password
# dialog), as the user for a "just me" install.
# Arguments: <downloaded pkg> <its SHA-256, already signature-checked>
# The installer's preinstall stops the app, its postinstall opens the new one.
cat > "$APP/Contents/Resources/update.sh" <<'EOF'
#!/bin/bash
pkg="$1"
expected="$2"
log() { /usr/bin/logger -t CryptoBeat "update: $*"; }

[[ -f "$pkg" && "$expected" =~ ^[0-9a-f]{64}$ ]] || { log "bad arguments"; exit 1; }

# The download folder is writable by the user: install from a private copy,
# and check that copy is exactly the signed file
work="$(mktemp -d)" || exit 1
trap 'rm -rf "$work"' EXIT
cp "$pkg" "$work/update.pkg" || { log "copy failed"; exit 1; }
rm -f "$pkg"
actual="$(/usr/bin/shasum -a 256 "$work/update.pkg" | awk '{print $1}')"
[[ "$actual" == "$expected" ]] || { log "checksum mismatch, not installing"; exit 1; }

if [[ $EUID -eq 0 ]]; then target="/"; else target="CurrentUserHomeDirectory"; fi

# Let the app finish showing "Installing…"
sleep 1
/usr/sbin/installer -pkg "$work/update.pkg" -target "$target"
status=$?
log "installer finished with status $status"
exit $status
EOF
chmod 755 "$APP/Contents/Resources/update.sh"
bash -n "$APP/Contents/Resources/update.sh"

# Ad-hoc signature (no Apple Developer ID). Must be last change to the bundle.
# Strip extended attributes first (quarantine etc.). macOS's protected
# com.apple.provenance stays; Installer restores it as an attribute.
step "Signing (ad-hoc)"
xattr -cr "$APP"
codesign --force --sign - "$APP" 2>/dev/null
codesign --verify --strict "$APP"

# ---------------------------------------------------------------------------
# 4. Installer scripts
#    "Install for all users": run as root, destination /Library/...
#    "Install for me only":   run as the user, destination ~/Library/...
# ---------------------------------------------------------------------------

step "Creating installer scripts"

# Shared header: settings, install mode, and the user to set the agent up for
SCRIPT_HEADER="$WORK/header.sh"
cat > "$SCRIPT_HEADER" <<EOF
#!/bin/bash
APP_NAME="$APP_NAME"
INSTALL_FOLDER="$INSTALL_FOLDER"
PKG_ID="$PKG_ID"
EOF
cat >> "$SCRIPT_HEADER" <<'EOF'

# $2 = destination folder chosen in the installer
INSTALL_DIR="$2"
APP="$INSTALL_DIR/$APP_NAME.app"

if [[ $EUID -eq 0 ]]; then
    # All users: act for the user logged in at the screen
    mode="system"
    console_user="$(stat -f %Su /dev/console 2>/dev/null || true)"
    case "$console_user" in
        ""|root|loginwindow|_mbsetupuser) console_user="" ;;
    esac
    console_uid=""
    [[ -n "$console_user" ]] && console_uid="$(id -u "$console_user")"
    as_user() { launchctl asuser "$console_uid" sudo -u "$console_user" "$@"; }
else
    # Just me: the installer already runs as this user
    mode="user"
    console_user="$(id -un)"
    console_uid="$EUID"
    as_user() { "$@"; }
fi

user_home=""
if [[ -n "$console_user" ]]; then
    user_home="$(dscl . -read "/Users/$console_user" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
fi

# Both possible install locations
SYSTEM_DIR="/Library/Application Support/$INSTALL_FOLDER"
USER_DIR=""
[[ -n "$user_home" ]] && USER_DIR="$user_home/Library/Application Support/$INSTALL_FOLDER"
EOF

# preinstall: stop and unregister any installed copy (update, reinstall, or
# switching between "all users" and "just me")
{
    cat "$SCRIPT_HEADER"
    cat <<'EOF'

if [[ -n "$console_user" ]]; then
    for dir in "$SYSTEM_DIR" "$USER_DIR"; do
        [[ -n "$dir" ]] || continue
        bin="$dir/$APP_NAME.app/Contents/MacOS/$APP_NAME"
        if [[ -x "$bin" ]]; then
            as_user "$bin" --unregister || true
        fi
    done
fi

if [[ "$mode" == system ]]; then
    pkill -x "$APP_NAME" || true
    # Switching from "just me" to "all users": remove the per-user copy
    if [[ -n "$USER_DIR" && -d "$USER_DIR" ]]; then
        rm -rf "$USER_DIR"
        pkgutil --volume "$user_home" --forget "$PKG_ID" >/dev/null 2>&1 || true
    fi
else
    pkill -u "$EUID" -x "$APP_NAME" || true
fi
exit 0
EOF
} > "$SCRIPTS/preinstall"

# postinstall: open the app as the user. The app registers the background
# agent and hands over to it (this must happen from a normal launch, not
# from a command line registration, for macOS to accept it).
{
    cat "$SCRIPT_HEADER"
    cat <<'EOF'

if [[ -n "$console_user" ]]; then
    as_user /usr/bin/open -g "$APP" || true
fi
exit 0
EOF
} > "$SCRIPTS/postinstall"

chmod 755 "$SCRIPTS/preinstall" "$SCRIPTS/postinstall"
bash -n "$SCRIPTS/preinstall"
bash -n "$SCRIPTS/postinstall"

# ---------------------------------------------------------------------------
# 5. Component package
# ---------------------------------------------------------------------------

step "Building component package"

# Not relocatable: always install to INSTALL_DIR, even if another copy with
# the same bundle id exists somewhere else on disk.
# Not version-checked: reinstalling the same or an older version works.
COMPONENT_PLIST="$WORK/component.plist"
pkgbuild --analyze --root "$PAYLOAD" "$COMPONENT_PLIST" >/dev/null
plutil -replace 0.BundleIsRelocatable -bool NO "$COMPONENT_PLIST"
plutil -replace 0.BundleIsVersionChecked -bool NO "$COMPONENT_PLIST"
plutil -replace 0.BundleOverwriteAction -string upgrade "$COMPONENT_PLIST"

pkgbuild \
    --root "$PAYLOAD" \
    --component-plist "$COMPONENT_PLIST" \
    --install-location "$INSTALL_DIR" \
    --scripts "$SCRIPTS" \
    --identifier "$PKG_ID" \
    --version "$VERSION" \
    --ownership recommended \
    "$COMPONENT_PKG" >/dev/null

# ---------------------------------------------------------------------------
# 6. Product installer (title, welcome page, macOS version check)
# ---------------------------------------------------------------------------

step "Building installer"

cat > "$RESOURCES/welcome.html" <<EOF
<!DOCTYPE html>
<html><head><meta charset="utf-8">
<style>body{font-family:-apple-system,sans-serif;font-size:13px;line-height:1.5}</style>
</head><body>
<h3>CryptoBeat $VERSION</h3>
<p>CryptoBeat shows a live stock or crypto price from Bybit in your menu bar. Click the price to search and choose another stock or cryptocurrency.</p>
<ul>
  <li>It starts automatically when you log in.</li>
  <li>It appears in <b>System Settings → General → Login Items &amp; Extensions → Background App Activity</b>.</li>
  <li>It has no window and no Dock icon, and is not listed in Applications.</li>
</ul>
<p>On the next pages, click <b>Change Install Location…</b> to choose:</p>
<ul>
  <li><b>Install for all users of this computer</b> (needs an administrator password). Recommended: the app can't be modified without admin rights.</li>
  <li><b>Install for me only</b>: no administrator password needed.</li>
</ul>
<p>To remove it later, click the price in the menu bar, then click the trash icon in the bottom-left corner.</p>
</body></html>
EOF

cat > "$WORK/distribution.xml" <<EOF
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
    <title>$APP_NAME</title>
    <welcome file="welcome.html" mime-type="text/html"/>
    <options customize="never" require-scripts="true" hostArchitectures="arm64,x86_64"/>
    <domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="true"/>
    <allowed-os-versions>
        <os-version min="$MIN_MACOS"/>
    </allowed-os-versions>
    <choices-outline>
        <line choice="default"/>
    </choices-outline>
    <choice id="default" title="$APP_NAME">
        <pkg-ref id="$PKG_ID"/>
    </choice>
    <pkg-ref id="$PKG_ID" version="$VERSION" onConclusion="none">$(basename "$COMPONENT_PKG")</pkg-ref>
</installer-gui-script>
EOF

productbuild \
    --distribution "$WORK/distribution.xml" \
    --package-path "$WORK" \
    --resources "$RESOURCES" \
    "$DMG_STAGING/$INSTALLER_PKG_NAME" >/dev/null

# Update files for the GitHub release: the same installer, plus its signature
cp "$DMG_STAGING/$INSTALLER_PKG_NAME" "$UPDATE_PKG"
if [[ -n "${UPDATE_SIGNING_KEY:-}" ]]; then
    step "Signing the update"
    [[ -n "$UPDATE_PUBLIC_KEY" ]] || { echo "update-public-key.txt is missing" >&2; exit 1; }
    swift "$SIGNING_TOOL" sign "$UPDATE_PKG" "$VERSION" > "$UPDATE_SIG"
    # Catch a signing key that doesn't match the public key in the app
    swift "$SIGNING_TOOL" verify "$UPDATE_PKG" "$VERSION" "$UPDATE_SIG" "$UPDATE_KEY_FILE" >/dev/null || {
        echo "UPDATE_SIGNING_KEY doesn't match update-public-key.txt" >&2; exit 1; }
else
    echo "    (UPDATE_SIGNING_KEY not set: $APP_NAME.pkg is not signed for updates)"
fi

# ---------------------------------------------------------------------------
# 7. DMG
# ---------------------------------------------------------------------------

step "Creating DMG"

# README: a web link to the online guide. Finder hides ".webloc", so it shows
# as "README". (It can't be shown as "README.md": Finder never hides an
# extension when the rest of the name looks like one, e.g. "README.md".)
README_LINK="$DMG_STAGING/README.webloc"
cat > "$README_LINK" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>URL</key><string>$GUIDE_URL</string>
</dict>
</plist>
EOF
plutil -lint "$README_LINK" >/dev/null

# Give the installer the app icon in Finder
set_icon() {  # <icns> <file>
    osascript -l JavaScript -e "
        ObjC.import('AppKit');
        \$.NSWorkspace.sharedWorkspace.setIconForFileOptions(
            \$.NSImage.alloc.initWithContentsOfFile('$1'), '$2', 0)" >/dev/null 2>&1 || true
}
ICNS="$APP/Contents/Resources/AppIcon.icns"
[[ -f "$ICNS" ]] && set_icon "$ICNS" "$DMG_STAGING/$INSTALLER_PKG_NAME"

# dmgbuild writes the window layout (.DS_Store) directly, without driving
# Finder, so it also works on GitHub's build machines. Installed once into
# .build-tools/ (pinned version). Prints its path, or fails.
find_dmgbuild() {
    if command -v dmgbuild >/dev/null; then command -v dmgbuild; return 0; fi
    local venv="$TOOLS/dmgbuild-$DMGBUILD_VERSION"
    if [[ ! -x "$venv/bin/dmgbuild" ]]; then
        rm -rf "$venv"
        python3 -m venv "$venv" >/dev/null 2>&1 \
            && "$venv/bin/pip" install --quiet --disable-pip-version-check \
                   "dmgbuild==$DMGBUILD_VERSION" >/dev/null 2>&1 \
            || { rm -rf "$venv"; return 1; }
    fi
    echo "$venv/bin/dmgbuild"
}

# Designed window: background, icon positions, no toolbar/sidebar, disk icon
designed_dmg() {
    local dmgbuild assets="$WORK/dmg-assets"
    dmgbuild="$(find_dmgbuild)" || { echo "    (couldn't install dmgbuild)"; return 1; }
    mkdir -p "$assets"

    # Background (scripts/dmg-background.swift), normal + Retina in one file
    swift "$DMG_BACKGROUND_SCRIPT" "$assets" || return 1
    tiffutil -cathidpicheck "$assets/background.png" "$assets/background@2x.png" \
        -out "$assets/background.tiff" >/dev/null 2>&1 || return 1

    # Disk icon: the app icon without the 1024 px image, to keep the DMG small
    local volume_icon=""
    if [[ -d "${ICONSET:-}" ]]; then
        cp -R "$ICONSET" "$assets/VolumeIcon.iconset"
        rm -f "$assets/VolumeIcon.iconset/icon_512x512@2x.png"
        iconutil -c icns "$assets/VolumeIcon.iconset" -o "$assets/VolumeIcon.icns" && volume_icon="$assets/VolumeIcon.icns"
    fi

    # Positions must match scripts/dmg-background.swift
    cat > "$assets/settings.py" <<'EOF'
import os
env = os.environ
format = "UDZO"
files = [env["DMG_PKG"], env["DMG_README"]]
icon = env.get("DMG_VOLUME_ICON") or None
background = env["DMG_BACKGROUND"]
window_rect = ((200, 140), (640, 480))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False
icon_size = 112
text_size = 13
icon_locations = {
    os.path.basename(env["DMG_PKG"]): (200, 190),
    os.path.basename(env["DMG_README"]): (440, 190),
}
hide_extensions = [os.path.basename(env["DMG_README"])]
EOF
    DMG_PKG="$DMG_STAGING/$INSTALLER_PKG_NAME" \
    DMG_README="$README_LINK" \
    DMG_VOLUME_ICON="$volume_icon" \
    DMG_BACKGROUND="$assets/background.tiff" \
        "$dmgbuild" -s "$assets/settings.py" "$APP_NAME" "$DMG" >/dev/null 2>&1
}

# Plain window (fallback): diskutil replaces hdiutil (deprecated); fall back
# to hdiutil where diskutil can't create images
plain_dmg() {
    rm -f "$DMG"
    if ! diskutil image create from --format UDZO --volumeName "$APP_NAME" \
            "$DMG_STAGING" "$DMG" >/dev/null 2>&1; then
        rm -f "$DMG"
        hdiutil create -volname "$APP_NAME" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DMG" >/dev/null 2>&1 \
            || { echo "DMG creation failed" >&2; exit 1; }
    fi
}

rm -f "$DMG"
if ! designed_dmg; then
    rm -f "$DMG"
    if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
        echo "Couldn't create the designed DMG window" >&2
        exit 1
    fi
    echo "    (designed window unavailable: making a plain DMG)"
    plain_dmg
fi
[[ -f "$ICNS" ]] && set_icon "$ICNS" "$DMG"

# Keep only the DMG
rm -rf "$WORK"

step "Done"
echo "    $DMG"
if [[ -f "$UPDATE_SIG" ]]; then echo "    $UPDATE_PKG (+ .sig, for the release)"; fi
echo "    Version $VERSION (build $BUILD_NUMBER)"
