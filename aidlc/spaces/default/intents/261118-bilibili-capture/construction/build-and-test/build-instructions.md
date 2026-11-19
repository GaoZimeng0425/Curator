# 构建指令 — bilibili-capture

上游:三单元 code-generation-plan 的 Testing Contract(同源)、build.sh 现行流水线。

## 构建命令(验证线,测试契约 custom 口径)

```bash
xcodegen generate          # 新文件入工程(u1/u2/u3 各自代码生成步骤已执行)
xcodebuild build -scheme Curator   # 编译通过=验证完成线
```

既有佐证:三单元检查点均以 `./build.sh --skip-gates`(含 archive/codesign/DMG/安装/冒烟)验证 exit 0(最近一次 2026-11-19 14:47,BUILD SUCCEEDED + 冒烟 exit 0)。

## 构建产物链(既有 build.sh,本意图零改动)

门 C/D(format/lint)→ 门 A/A′/A″(测试,发布时)→ archive → codesign(octok-dev)→ DMG → 安装 /Applications → 冒烟自检 → 重启。

## 说明

- 本意图未改 build.sh/project.yml 构建配置(NEVER 手改 pbxproj;新增源文件经 xcodegen 入工程)。
- Unit u1/u2/u3 的 Swift 源与测试文件均已在三次单元检查点构建验证。
