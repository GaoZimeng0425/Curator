#!/usr/bin/env bash
# Curator 本地发布脚本（team.md ## Deployment 在案：发布=本地打包；模式参考 NemoNotch，取值 Curator 自有）
# 流水线：发布前门（门 C/D 格式静态 → 门 A Swift 全量单测 → 门 A′/A″ extractor
#        → 门 B Android assembleDebug+testDebugUnitTest）→ ①archive → ②导出 .app
#        → ③codesign 真签名 → ④DMG（keep-last 轮换）→ ⑤安装 /Applications（recreate）→ 冒烟自检
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$PWD"
BUILD_DIR="$ROOT/.build"
APP_NAME="Curator.app"
IDENTITY="octok-dev"          # cd-config ③ 在案取值；NemoLOOPDev/VelaDev 不启用
SKIP_GATES="${1:-}"

step() { printf '\n\033[1;36m[%s]\033[0m %s\n' "$(date +%H:%M:%S)" "$*"; }
die()  { printf '\033[1;31mFAILED:\033[0m %s\n' "$*" >&2; exit 1; }

# ── 版本取值：版本=最后一个 git tag（无 tag 回退 0.1.0，environment-inventory V8 约束）；build=commit 数 ──
VERSION="$(git tag --sort=-v:refname 2>/dev/null | head -1 || true)"
[ -n "$VERSION" ] || VERSION="0.1.0"
VERSION="${VERSION#v}"                       # v0.1.0 → 0.1.0（Info.plist 语义版本不带 v）
BUILD_NUM="$(git rev-list --count HEAD)"
step "版本 $VERSION (build $BUILD_NUM) @ $(git rev-parse --short HEAD)"

mkdir -p "$BUILD_DIR"

# ── 发布前门：本地三栈门（ci-config.md 表 A/A′/A″/C/D 照抄 + 门 B Android · FR6.1
#    261122-android-share-capture 增补批；覆盖率证据在 test-results.md）──
if [ "$SKIP_GATES" != "--skip-gates" ]; then
  step "门 C 格式：swiftformat --lint"
  swiftformat --lint . >"$BUILD_DIR/gate-swiftformat.log" 2>&1 || { cat "$BUILD_DIR/gate-swiftformat.log"; die "门 C swiftformat 有违规"; }
  ( cd extractor && npx prettier --check . ) || die "门 C prettier 有违规"

  step "门 D 静态检查：swiftlint"
  swiftlint lint >"$BUILD_DIR/gate-swiftlint.log" 2>&1 || { cat "$BUILD_DIR/gate-swiftlint.log"; die "门 D swiftlint 非 0"; }

  step "门 A 全量测试：xcodebuild test（Swift 238 基线）"
  set -o pipefail
  rm -rf "$BUILD_DIR/release-gates.xcresult"
  # 失败摘要是 `grep | head`：匹配行一多，head 读满先退、grep 吃 SIGPIPE（141），pipefail 下
  # 会抢在 die 前面把脚本带崩——只看到退出码 141、没有「门 A 有失败」这行（2026-12-23 实锤），故 || true
  xcodebuild test -project Curator.xcodeproj -scheme Curator \
    -enableCodeCoverage YES \
    -resultBundlePath "$BUILD_DIR/release-gates.xcresult" \
    | tee "$BUILD_DIR/gate-xcodebuild-test.log" | grep -E "Test Suite|Executed|error:" | tail -20 \
    || { grep -E "error:|failed" "$BUILD_DIR/gate-xcodebuild-test.log" | head || true; die "门 A Swift 测试有失败"; }
  set +o pipefail

  # 提取引擎门（2026-11-22 起替代原 extension 双门：扩展壳已删，只剩 extractor 包）
  step "门 A′/A″ extractor：tsc / vitest"
  ( cd extractor && npx tsc --noEmit ) || die "门 A′ extractor tsc 有错误"
  ( cd extractor && npm test -- --coverage ) || die "门 A″ vitest 有失败"

  # 门 B Android（FR6.1 · 2026-11-23 增补批）：assembleDebug + 全量单测——
  # Android 变更进发布流水线；JAVA_HOME 注入同 README（Homebrew OpenJDK 不在
  # /usr/libexec/java_home 视野）。日志留痕 .build/gate-android.log。
  # 2026-11-24 加固：PATH 里没有 Homebrew java 时，which java 落到 /usr/bin/java
  # （系统转发壳），反推出无效的 JAVA_HOME=/usr——gradlew 客户端会在内核里空转且零输出
  # （真机实锤，kill -9 才清掉）。推断结果目录下没有 release 文件即判无效，退回 keg-only 路径。
  step "门 B Android：assembleDebug + testDebugUnitTest"
  _java_home="$(dirname "$(dirname "$(readlink -f "$(which java)")")")"
  [ -f "${_java_home}/release" ] || _java_home="/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
  [ -f "${_java_home}/release" ] || die "找不到可用 JDK（推断得 ${_java_home}）——请把 Homebrew openjdk@17 的 bin 放进 PATH"
  export JAVA_HOME="${_java_home}"
  ( cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest ) \
    >"$BUILD_DIR/gate-android.log" 2>&1 \
    || { tail -50 "$BUILD_DIR/gate-android.log"; die "门 B Android 构建/测试有失败"; }
  step "发布前门全绿 ✓"
else
  step "跳过发布前门（--skip-gates）——仅限冒烟/调试用，正式发布禁止"
fi

# ── ① archive（无签名：沿 project.yml CODE_SIGNING_ALLOWED=NO——Xcode 27 对 App Group
#      entitlement 索要 profile 会挡构建；真签名在 ③ 手签补回，见下）──
step "① xcodebuild archive（Release，无签名）"
rm -rf "$BUILD_DIR/Curator.xcarchive" "$BUILD_DIR/export"
xcodebuild archive -project Curator.xcodeproj -scheme Curator \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$BUILD_DIR/Curator.xcarchive" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUM" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  >"$BUILD_DIR/archive.log" 2>&1 || { grep -E "error:" "$BUILD_DIR/archive.log" | head || true; die "archive 失败"; }

# ── ② 导出 .app（自 xcarchive Products；无签名产物）──
step "② 导出 $APP_NAME"
mkdir -p "$BUILD_DIR/export"
APP="$BUILD_DIR/export/$APP_NAME"
cp -R "$BUILD_DIR/Curator.xcarchive/Products/Applications/$APP_NAME" "$APP"
plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$BUILD_NUM" "$APP/Contents/Info.plist"

# ── ③ codesign 拨回真签名（手签不需要 profile——绕开 Xcode 27 构建期阻点；
#      先签内层 .appex 再签主 app，各自携带自身 entitlements）──
step "③ codesign（${IDENTITY}）"
APPX="$APP/Contents/PlugIns/ShareExtension.appex"
[ -d "$APPX" ] || die "未找到嵌入 $APPX"
codesign --force --sign "$IDENTITY" --entitlements "$ROOT/ShareExtension/ShareExtension.entitlements" "$APPX"
codesign --force --sign "$IDENTITY" --entitlements "$ROOT/Curator/Curator.entitlements" "$APP"
codesign --verify --deep --strict "$APP" || die "签名校验失败"
step "签名校验通过（--deep --strict）✓"

# ── ④ DMG（keep-last 轮换：新 DMG 生成前，既有最新版挪为 previous 保留）──
step "④ hdiutil DMG（keep-last）"
PREV="$(ls -t "$BUILD_DIR"/Curator-*.dmg 2>/dev/null | grep -v previous | head -1 || true)"
if [ -n "$PREV" ]; then mv -f "$PREV" "$BUILD_DIR/Curator.previous.dmg"; echo "保留上一版：$(basename "$PREV") → Curator.previous.dmg"; fi
DMG="$BUILD_DIR/Curator-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -volname "Curator" -srcfolder "$APP" -ov -format UDZO "$DMG" >"$BUILD_DIR/dmg.log" 2>&1 || die "DMG 打包失败"

# ── ⑤ 安装 /Applications（recreate：数据在 ~/Library 不受影响；先退出现有进程）──
step "⑤ 安装到 /Applications（recreate）"
# 只结束界面进程：killall 会连带杀掉 agent 侧的 `Curator --mcp` 转发进程（同名），MCP 随之断开
for pid in $(pgrep -x Curator 2>/dev/null || true); do
  case "$(ps -o args= -p "$pid" 2>/dev/null)" in
    *--mcp*) ;;
    *) kill "$pid" 2>/dev/null || true ;;
  esac
done
sleep 1
rm -rf "/Applications/$APP_NAME"
cp -R "$APP" "/Applications/$APP_NAME"

# ── 安装后冒烟：启动自检（退出码 0 + 统计输出 = 健康；deployment-strategy 在案）──
# 看门狗（2026-11-22）：autoquit 正常 2s 退出，但实测存在非确定性启动挂死
# （窗口恢复到副屏的时序，3 挂 2 过）——有 timeout 就套上，防流水线无限等。
# 经 LaunchServices 启动（2026-11-23 实测）：直接执行二进制时 SwiftUI 迟迟不建窗口场景——
# 主线程空闲等事件、自检所在的 .task 永远不跑（新旧包同样：直启 5 次 5 挂；同一自检经 open 2 次全过，约 6s）。
# open -W 只保证「拉起并等到退出」，不透传应用退出码——所以另查统计输出非空（自检跑过才有输出）。
# die 文案里变量一律写成 ${VAR}：$VAR 后紧跟全角字符会被 bash 粘进变量名，报 unbound variable 并吞掉真因。
step "冒烟：--curator-dump-stats --curator-autoquit"
rm -f "$BUILD_DIR/smoke.log" "$BUILD_DIR/smoke.err"
set +e
if command -v timeout >/dev/null 2>&1; then
  timeout 60 open -n -W --stdout "$BUILD_DIR/smoke.log" --stderr "$BUILD_DIR/smoke.err" "/Applications/$APP_NAME" --args --curator-dump-stats --curator-autoquit
else
  open -n -W --stdout "$BUILD_DIR/smoke.log" --stderr "$BUILD_DIR/smoke.err" "/Applications/$APP_NAME" --args --curator-dump-stats --curator-autoquit
fi
SMOKE_RC=$?
set -e
cat "$BUILD_DIR/smoke.log"
if [ "$SMOKE_RC" -ne 0 ] || [ ! -s "$BUILD_DIR/smoke.log" ]; then
  # 看门狗只杀得了 open，挂住的冒烟实例要另清
  pkill -f -- '--curator-dump-stats --curator-autoquit' 2>/dev/null || true
  [ "$SMOKE_RC" -eq 0 ] || die "冒烟失败（退出码 ${SMOKE_RC}）——回滚按 rollback-runbook.md（重装 Curator.previous.dmg）"
  die "冒烟失败（应用没有输出统计：自检未跑到，stderr 见 ${BUILD_DIR}/smoke.err）——回滚按 rollback-runbook.md（重装 Curator.previous.dmg）"
fi

# 冒烟实例已自行退出；重新拉起正式实例（否则装完应用就是没开着：无窗口、MCP / 扩展通道也不在）。
# 冒烟实例刚退出时，LaunchServices 偶尔回 -600（进程找不到；2026-12-23 实锤，隔几秒再开就好）——
# 隔 2 秒重试，最多 5 次；仍不行就报出来，不无限等
step "启动 /Applications/${APP_NAME}"
launched=0
for attempt in 1 2 3 4 5; do
  if open "/Applications/${APP_NAME}" 2>/dev/null; then launched=1; break; fi
  sleep 2
done
[ "$launched" -eq 1 ] || die "启动失败（连续 5 次 LaunchServices 拒绝拉起）——手动打开 ${APP_NAME} 即可"

step "发布完成 ✓  DMG=$DMG  版本=$VERSION (build $BUILD_NUM)"
