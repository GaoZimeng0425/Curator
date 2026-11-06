import Foundation

// MARK: - 链接识别（手录/剪贴板的统一入口）

//
// 规则：
// 1. 已是 http(s) URL → 原样；
// 2. 裸域名（github.com、github.com/a/b?q=1 等，host ≥ 两段、末段纯字母 2–24、可带路径/查询/锚点）→ 补 https://；
// 3. 其余（"swift build"、"0c-ime"、「foo.bar-baz」非法）→ nil，调用方按名称手录。
// 误判（如 readme.md）代价可见可删，优于静默。

nonisolated enum URLFixup {
    static func httpsURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }

        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https"
        {
            return url
        }

        let pattern = /^([a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?\.)+[a-zA-Z]{2,24}([\/?#][^\s]*)?$/
        guard trimmed.wholeMatch(of: pattern) != nil else { return nil }
        return URL(string: "https://" + trimmed)
    }
}
