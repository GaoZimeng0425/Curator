import Foundation

// MARK: - 同一条里能看大图的图（封面在前，正文图按出现顺序）

/// 大图里的一张
nonisolated struct ViewerImage: Equatable {
    /// 它在详情里的位置：收回时落到这儿
    nonisolated enum Place: Hashable {
        case cover
        /// 正文里第几个 <img>（从 0 数，徽章也占号）
        case body(Int)
    }

    /// 原图地址：正文图与远程封面是 http(s)，本地封面是文件地址
    let url: URL
    let place: Place
    /// 详情里显示的尺寸：原图取到之前按它的宽高比摆
    let displaySize: CGSize
    var caption: String?
    /// 图上带的链接（已换算成浏览器里看的地址）
    var link: URL?
}

nonisolated enum ImageGallery {
    /// 翻页列表：封面在前，正文图按出现顺序；和封面同一地址的正文图不重复算
    static func images(cover: ViewerImage?, body: [ViewerImage]) -> [ViewerImage] {
        guard let cover else { return body }
        let coverAddress = address(cover.url)
        return [cover] + body.filter { address($0.url) != coverAddress }
    }

    /// 点中的那张在列表里排第几；正文里那张因为和封面同一地址没单独进列表的，算封面那张
    static func index(of clicked: ViewerImage, in images: [ViewerImage]) -> Int? {
        images.firstIndex { $0.place == clicked.place }
            ?? images.firstIndex { address($0.url) == address(clicked.url) }
    }

    /// 比较地址用：协议与域名不分大小写，# 后面的不算
    private static func address(_ url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else { return url.absoluteString }
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        parts.fragment = nil
        return parts.string ?? url.absoluteString
    }

    /// 图注：有意义的 alt；没有就用这张图上方最近的标题；都没有就不出
    static func caption(alt: String, heading: String, url: URL) -> String? {
        let text = collapsed(alt)
        if isMeaningful(text, url: url) {
            return text
        }
        let title = collapsed(heading)
        return title.isEmpty ? nil : title
    }

    /// 编辑器贴图时自动填的占位词，等于没写
    private static let placeholderAlts: Set<String> = ["image", "img", "图片", "图像"]

    private static func isMeaningful(_ alt: String, url: URL) -> Bool {
        guard !alt.isEmpty, !placeholderAlts.contains(alt.lowercased()) else { return false }
        let fileName = #/[^/]+\.(?:png|jpe?g|gif|webp|svg|avif|bmp|tiff?|heic|ico)/#.ignoresCase()
        guard alt.wholeMatch(of: fileName) == nil else { return false }
        return alt != url.deletingPathExtension().lastPathComponent
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
