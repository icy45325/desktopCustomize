#!/usr/bin/env bash
# 打包 macOS 可双击运行的 ChatDemo.app（内含 Qt，拷到别的 Mac 上不用装 Qt），并生成 .dmg / .zip。
#
# 用法（在 chat-demo-qt 目录下）：
#   ./packaging/macos/package.sh
# 可选环境变量：
#   QT_PREFIX=/path/to/Qt/6.x/macos   Qt 安装目录（默认：Homebrew 的 qt，或 PATH 里 qmake 所在的 Qt）
#   ARCHS="arm64;x86_64"               构建架构（默认：官方 Qt 时构建通用二进制，Homebrew Qt 时只构建本机架构）
#   SIGN_IDENTITY="Developer ID Application: …"  用开发者证书签名（默认 ad-hoc 签名，仅本机 / 熟人间使用）
#   SKIP_DMG=1                          不生成 .dmg
#   SKIP_SMOKE=1                        跳过打包后的冒烟测试
#
# 产物：dist/ChatDemo.app、dist/ChatDemo-<版本>-macOS.dmg、dist/ChatDemo-<版本>-macOS.zip
set -euo pipefail

cd "$(dirname "$0")/../.."
ROOT="$(pwd)"
BUILD="$ROOT/build-release"
DIST="$ROOT/dist"

# 1. 找 Qt
if [[ -z "${QT_PREFIX:-}" ]]; then
    if command -v brew >/dev/null 2>&1 && brew --prefix qt >/dev/null 2>&1; then
        QT_PREFIX="$(brew --prefix qt)"
    elif command -v qmake >/dev/null 2>&1; then
        QT_PREFIX="$(qmake -query QT_INSTALL_PREFIX)"
    else
        echo "找不到 Qt。请先 brew install qt，或设置 QT_PREFIX=/path/to/Qt/6.x/macos" >&2
        exit 1
    fi
fi
MACDEPLOYQT="$QT_PREFIX/bin/macdeployqt"
[[ -x "$MACDEPLOYQT" ]] || MACDEPLOYQT="$(command -v macdeployqt || true)"
[[ -x "$MACDEPLOYQT" ]] || { echo "找不到 macdeployqt（应在 $QT_PREFIX/bin 下）" >&2; exit 1; }
echo "==> Qt: $QT_PREFIX"

# Homebrew 的 Qt 只有本机架构；官方安装器的 Qt 是通用二进制，可以同时构建 Apple 芯片和 Intel
if [[ -z "${ARCHS:-}" ]]; then
    if lipo -archs "$QT_PREFIX/lib/QtCore.framework/QtCore" 2>/dev/null | grep -q "x86_64" &&
       lipo -archs "$QT_PREFIX/lib/QtCore.framework/QtCore" 2>/dev/null | grep -q "arm64"; then
        ARCHS="arm64;x86_64"
    else
        ARCHS="$(uname -m)"
    fi
fi
echo "==> 架构: $ARCHS"

# 2. Release 构建
cmake -S "$ROOT" -B "$BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$QT_PREFIX" \
    -DCMAKE_OSX_ARCHITECTURES="$ARCHS"
cmake --build "$BUILD" -j "$(sysctl -n hw.ncpu)"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$BUILD/bin/ChatDemo.app/Contents/Info.plist")"
rm -rf "$DIST"
mkdir -p "$DIST"
APP="$DIST/ChatDemo.app"
cp -R "$BUILD/bin/ChatDemo.app" "$APP"

# 3. 把 Qt 框架、插件、QML 模块拷进 .app
#    -qmldir 让它扫描我们的 QML 用到了哪些模块；Basic 样式是在 C++ 里选的，扫描不到，下面单独确认
echo "==> macdeployqt"
"$MACDEPLOYQT" "$APP" -qmldir="$ROOT/qml" -always-overwrite -verbose=1

QML_DIR="$APP/Contents/Resources/qml"
if [[ ! -d "$QML_DIR/QtQuick/Controls/Basic" && -d "$QT_PREFIX/qml/QtQuick/Controls/Basic" ]]; then
    echo "==> 补充 QtQuick.Controls.Basic 样式"
    mkdir -p "$QML_DIR/QtQuick/Controls"
    cp -R "$QT_PREFIX/qml/QtQuick/Controls/Basic" "$QML_DIR/QtQuick/Controls/"
    # 新拷进来的插件也要改成从 .app 内加载 Qt
    "$MACDEPLOYQT" "$APP" -qmldir="$ROOT/qml" -always-overwrite -verbose=0
fi

# 用不到的插件：数据库驱动（macdeployqt 会顺带拷进来，还依赖本机没有的 ODBC / PostgreSQL 客户端库）
rm -rf "$APP/Contents/PlugIns/sqldrivers"

# 4. 签名（ad-hoc 签名在 Apple 芯片上是运行的必要条件；改动 .app 后必须重签）
IDENTITY="${SIGN_IDENTITY:--}"
echo "==> codesign ($IDENTITY)"
if [[ "$IDENTITY" == "-" ]]; then
    codesign --force --deep --sign - "$APP"
else
    codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP"
fi
codesign --verify --deep --strict "$APP"

# 5. 冒烟测试：用打包好的 .app 启动一次（约 2 秒，会闪一下窗口），确认 Qt 插件 / QML 模块都打进去了
if [[ -z "${SKIP_SMOKE:-}" ]]; then
    echo "==> 冒烟测试"
    LOG="$(mktemp)"
    if "$APP/Contents/MacOS/ChatDemo" --smoke >"$LOG" 2>&1 && grep -q "SMOKE OK" "$LOG"; then
        echo "    通过"
    else
        echo "    失败（.app 缺少依赖？）日志：" >&2
        tail -40 "$LOG" >&2
        exit 1
    fi
fi

# 6. 分发文件
ZIP="$DIST/ChatDemo-$VERSION-macOS.zip"
ditto -c -k --keepParent "$APP" "$ZIP"
if [[ -z "${SKIP_DMG:-}" ]]; then
    DMG="$DIST/ChatDemo-$VERSION-macOS.dmg"
    STAGE="$(mktemp -d)"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"      # 打开 .dmg 后把 App 拖到「应用程序」
    hdiutil create -volname "ChatDemo" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$STAGE"
fi

echo
echo "完成："
ls -lh "$DIST"
echo
echo "双击 dist/ChatDemo.app 运行，或打开 .dmg 把 ChatDemo 拖到「应用程序」。"
echo "发给别人时：未公证的 App 首次打开需放行一次（macOS 14 及更早：右键 → 打开；macOS 15 起：系统设置 → 隐私与安全性 → 仍要打开）。"
