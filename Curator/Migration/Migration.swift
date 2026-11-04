import Foundation

// MARK: - 迁移模块（u6-migration）

//
// 为什么独立成模块：迁移是全项目唯一同时触碰「旧 md 报告 + 旧 SwiftData 状态库 +
// 新统一资料库」三条数据面的写路径（ADR-005）。集中在此处才能守住两条硬边界——
// 原始 md 与旧库在任何阶段只读（BR6.6/NFR4.1），新库写入只经 C1 端口（NFR4.4）。
// 报告通道（DirectoryWatcher/根目录设置）随本模块落地退役（BR6.7）。
//
// 组件：MigrationRunner（编排）+ MigrationState（完成标记闭环）
// + LegacyReportSource（md 退役封装）+ LegacyStoreReader（旧库可失败只读，
// 即 functional-design 实体 LegacyStateSource 的落地——nfr-design R-02 双名并一）
// + ItemDraftSource（key 推导唯一授权入口，C1 增补落地前为注入协议位）
// + MigrationReport（值对象与 JSON 落盘留档）+ MigrationFirstRunCardState（U4 呈现契约面）。
