import Foundation

// MARK: - 收录落点规则（公众号文章直接进「微信文章」）

//
// 2026-12-02 用户裁决（原话：「增加一个目录, 和 github 同级, weixin 文章, 把 weixin 文章都收到这个目录里」，
// 随后在三种做法里选了「库里真建一个目录……以后新收的公众号文章也直接进这里、不进待整理」）。
// 这是全应用唯一一条按链接来源定的落点规则：公众号文章（mp.weixin.qq.com）收录时不落 `_inbox/`，
// 直接落顶级目录「微信文章」。口径三条：
// - 显式指定的目录优先（手机分享面板选的目录、agent `create` 的 dest_dir）——之后照样可以 move；
// - 「微信文章」目录不在了（删掉 / 改名）就不路由，公众号文章照旧进待整理——树由人管，App 不替人重建目录；
// - 这是链接域名的确定性规则，不是分类推断（Requirements §2：App 不内置 AI、不自动分类）。
// 所有收录渠道都汇在 WikiCaptureService.submit 一处，规则只在那里问一次。

nonisolated enum CaptureRouting {
    /// 「微信文章」：相对资料库根的顶级目录
    static let weixinArticleDirectory = "微信文章"
    /// 公众号文章的链接域
    static let weixinArticleHost = "mp.weixin.qq.com"

    /// 是否公众号文章：只认域 mp.weixin.qq.com（http / https 都算，域名不分大小写）。
    /// B 站分享链上的 `share_source=WEIXIN` 不算——那是 B 站视频，不是微信文章
    static func isWeixinArticle(_ url: String?) -> Bool {
        guard let url, let parsed = URL(string: url), let scheme = parsed.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return parsed.host?.lowercased() == weixinArticleHost
    }

    /// 缺省落点：显式目录 > 公众号文章规则 > 待整理。
    /// - Parameters:
    ///   - explicit: 调用方指定的目录（nil = 没指定）
    ///   - url: 条目链接
    ///   - weixinDirectoryExists: 库里此刻有没有「微信文章」这个目录
    static func destination(explicit: String?, url: String?, weixinDirectoryExists: Bool) -> String {
        if let explicit {
            return explicit
        }
        if weixinDirectoryExists, isWeixinArticle(url) {
            return weixinArticleDirectory
        }
        return "_inbox"
    }

    /// 资料库里此刻有没有「微信文章」这个顶级目录：只看盘上有没有（空目录也算），不替人建
    static func hasWeixinDirectory(under root: URL) -> Bool {
        var isDirectory: ObjCBool = false
        let path = root.appending(path: weixinArticleDirectory, directoryHint: .isDirectory).path
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}
