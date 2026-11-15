import AppKit
import SwiftUI

// MARK: - 站点图标（favicon → 同款芯片字母兜底）

//
// 先读本地缓存（~/Library/Caches/Curator/logos），没有就惰性抓 /favicon.ico；
// 抓不到/离线 → 字母兜底。真图与兜底共用同一个浅底芯片组件：
// 底色与多数站点深色 logo 有对比，字母用深字——看起来是同一个组件而不是两种东西。
//
// 性能（2026-11-14 实测）：旧实现在 body 里 NSImage(contentsOf:)，卡片每重算一次就同步读一次盘，
// 滚动时主线程被读盘卡住。现在图片只在 .task 里加载一次：磁盘读取放后台，解码后进内存缓存，
// body 只读 @State。

struct SiteLogoView: View {
    let host: String?
    var size: CGFloat = 18

    @State private var image: NSImage?

    var body: some View {
        // 无 URL（手录条目）→ 不渲染占位徽标
        if let host {
            logo(host: host)
        }
    }

    private func logo(host: String) -> some View {
        Group {
            if let image {
                SiteLogoChip(size: size) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.15)
                }
            } else {
                SiteLogoChip(size: size) {
                    Text(letter)
                        .font(.system(size: size * 0.56, weight: .semibold, design: .rounded))
                        .foregroundStyle(Design.Palette.logoChipInk)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
            }
        }
        .task(id: host) {
            image = await SiteLogoImageCache.shared.image(host: host)
        }
        .accessibilityHidden(true)
    }

    private var letter: String {
        host?.first.map { String($0).uppercased() } ?? "?"
    }
}

// MARK: - 内存缓存（按 host；命中直接返回，未命中后台读盘再解码）

final class SiteLogoImageCache {
    static let shared = SiteLogoImageCache()
    private let cache = NSCache<NSString, NSImage>()
    /// 已确认无图的 host：抓不到 favicon 的站点不反复走磁盘/网络
    private var misses: Set<String> = []

    func image(host: String) async -> NSImage? {
        if let hit = cache.object(forKey: host as NSString) {
            return hit
        }
        if misses.contains(host) {
            return nil
        }
        let url: URL? = if let cached = LogoStore.shared.cachedLogoURL(host: host) {
            cached
        } else {
            await LogoStore.shared.ensure(host: host)
        }
        guard let url else {
            misses.insert(host)
            return nil
        }
        // 读盘离开主线程；Data 可跨并发域传递，NSImage 回主线程再构造
        let data = await Task.detached(priority: .utility) {
            try? Data(contentsOf: url)
        }.value
        guard let data, let image = NSImage(data: data) else {
            misses.insert(host)
            return nil
        }
        cache.setObject(image, forKey: host as NSString)
        return image
    }
}

/// 统一芯片：浅底圆角方，内容居中并随形裁切。
private struct SiteLogoChip<Content: View>: View {
    let size: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(Design.Palette.logoChip)
            .frame(width: size, height: size)
            .overlay {
                content()
            }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}
