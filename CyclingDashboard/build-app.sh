#!/bin/zsh
set -e

APP_NAME="Cycling Catalog"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG="${1:-release}"   # 用法: ./build-app.sh [debug|release]
BUILD_DIR="$PROJECT_DIR/.build/$CONFIG"
APP_DIR="$BUILD_DIR/$APP_NAME.app"

cd "$PROJECT_DIR"

# 版本记录放在共享 Git 目录，避免切分支/worktree 重计；历史最高 Build 为 9（0.5.0）
GIT_COMMON_DIR="$(git -C "$PROJECT_DIR" rev-parse --path-format=absolute --git-common-dir)"
VERSION_DIR="$GIT_COMMON_DIR/versioning"
STATE_FILE="$VERSION_DIR/cycling-catalog.env"
HISTORY_LOG="$VERSION_DIR/cycling-catalog.log"
LOCK_DIR="$VERSION_DIR/cycling-catalog.lock"
LAST_KNOWN_VERSION="0.5.0"
LAST_KNOWN_BUILD=9

SHORT_VERSION="$LAST_KNOWN_VERSION"
BUILD_NUMBER="$LAST_KNOWN_BUILD"
BUILD_TIME=""
LOCK_HELD=0

release_lock() {
    if (( LOCK_HELD )); then
        rmdir "$LOCK_DIR" 2>/dev/null || true
        LOCK_HELD=0
    fi
}
trap release_lock EXIT

if [[ "$CONFIG" == "debug" ]]; then
    if [[ -f "$STATE_FILE" ]]; then
        source "$STATE_FILE"
    fi
    if (( BUILD_NUMBER < LAST_KNOWN_BUILD )); then
        BUILD_NUMBER="$LAST_KNOWN_BUILD"
    fi
    swift build          # 增量编译, 几秒
else
    mkdir -p "$VERSION_DIR"
    while ! mkdir "$LOCK_DIR" 2>/dev/null; do
        sleep 0.1
    done
    LOCK_HELD=1

    if [[ -f "$STATE_FILE" ]]; then
        source "$STATE_FILE"
    fi
    if (( BUILD_NUMBER < LAST_KNOWN_BUILD )); then
        BUILD_NUMBER="$LAST_KNOWN_BUILD"
    fi

    # 仅在 release 交付构建时取本地日期并预留递增 Build
    SHORT_VERSION="$(date +%Y%m%d)"
    BUILD_TIME="$(date +%Y-%m-%dT%H:%M:%S%z)"
    BUILD_NUMBER=$((BUILD_NUMBER + 1))
    GIT_SHA="$(git -C "$PROJECT_DIR" rev-parse --short HEAD)"
    if [[ -n "$(git -C "$PROJECT_DIR" status --porcelain)" ]]; then
        WORKTREE_STATE="dirty"
    else
        WORKTREE_STATE="clean"
    fi

    TMP_STATE="$STATE_FILE.tmp.$$"
    cat > "$TMP_STATE" <<STATE_EOF
SHORT_VERSION=$SHORT_VERSION
BUILD_NUMBER=$BUILD_NUMBER
BUILD_TIME=$BUILD_TIME
STATE_EOF
    mv -f "$TMP_STATE" "$STATE_FILE"
    echo "$BUILD_TIME v$SHORT_VERSION Build $BUILD_NUMBER $GIT_SHA ($WORKTREE_STATE) status=reserved" >> "$HISTORY_LOG"
    release_lock

    swift build -c release
fi

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BUILD_DIR/CyclingDashboard" "$APP_DIR/Contents/MacOS/"

ICON_PNG="$PROJECT_DIR/Assets/AppIcon.png"
ICONSET="$PROJECT_DIR/.build/AppIcon.iconset"
ICON_FILE="$BUILD_DIR/AppIcon.icns"
[[ -f "$ICON_PNG" ]] || { echo "Missing icon source: $ICON_PNG" >&2; exit 1; }
rm -rf "$ICONSET"
python3 "$PROJECT_DIR/generate-app-icon.py" "$ICON_PNG" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$ICON_FILE"
cp "$ICON_FILE" "$APP_DIR/Contents/Resources/"

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>CyclingDashboard</string>
    <key>CFBundleIdentifier</key>
    <string>com.tang.CyclingDashboard</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>CFBundleName</key>
    <string>Cycling Catalog</string>
    <key>CFBundleDisplayName</key>
    <string>Cycling Catalog</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${SHORT_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.sports</string>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR"

if [[ "$CONFIG" != "debug" ]]; then
    echo "$BUILD_TIME v$SHORT_VERSION Build $BUILD_NUMBER $GIT_SHA ($WORKTREE_STATE) status=ok" >> "$HISTORY_LOG"
    echo "Built ($CONFIG): $APP_DIR (v${SHORT_VERSION} · Build ${BUILD_NUMBER}, $BUILD_TIME)"
else
    echo "Built ($CONFIG): $APP_DIR (${SHORT_VERSION} · Build ${BUILD_NUMBER}, 未占号)"
fi
echo "打开: open \"$APP_DIR\""
