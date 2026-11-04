# Dependencies — Curator

## 外部依赖(第三方)

| 依赖 | 版本约束 | 引入方式 | 使用点 | 风险 |
|---|---|---|---|---|
| Kingfisher | `from: "8.0.0"`(SPM 远程包,github.com/onevcat/Kingfisher) | project.yml `packages:` 段 → Curator target `dependencies:` | 仅 `Curator/Views/Components.swift`(ProjectAvatar 的 KFImage) | 唯一依赖、单点使用;无 Package.resolved 提交在仓库(版本浮动于 8.x,由本地生成工程时解析) |

无其它运行时依赖;无 CocoaPods/Carthage;系统框架(SwiftUI/SwiftData/Observation/AppKit/Foundation)随 macOS 15 SDK。

外部服务依赖:仅 GitHub 头像只读 URL(`https://github.com/{owner}.png`,经 Kingfisher),失败静默回退首字母方片,不构成可用性风险。

## 内部跨包/跨模块依赖

无包级拆分(单 app target);以下为目录层依赖方向(→ 表示"依赖"):

```
Views → Stores(LibraryStore/UserStateStore)→ Parsing(DailyReportParser)→ Models
Views → App(AppModel/LibraryQuery)→ Models + Stores
Views → Theme(Design)
Stores → Models(Project/ProjectEntry/Source/URLNormalizer)
Parsing → Models(ProjectEntry、Source、URLNormalizer)
App  → Models + Stores
```

- 领域层(Models/)零内部依赖、不 import 上层——无循环引用
- `LibraryQuery` 特殊:纯函数但直接接收 `UserStateStore` 实例作参数(读状态做分区判定),是 Models 之外唯一被查询层触碰的有状态对象
- 测试 target 依赖 app target(`@testable import Curator`,TEST_HOST 宿主注入);Fixtures 目录以资源形式打进测试 bundle

## 构建依赖关系

- `Curator`(app)→ Kingfisher(SPM)
- `CuratorTests` → `Curator`(target 依赖 + TEST_HOST/BUNDLE_LOADER 指向 Curator.app 可执行文件)
- `project.pbxproj` 与 `Curator.xcscheme` 是 project.yml 的生成物——**改构建配置应改 project.yml 再重新生成**,直接改 pbxproj 会被覆盖

## 依赖健康度

- 零传递性第三方依赖负担;Kingfisher 为主流活跃库,8.x 为当前大版本
- 无版本锁定文件提交(升级全靠重新解析),对单人项目可接受,多人/CI 场景建议提交 Package.resolved
