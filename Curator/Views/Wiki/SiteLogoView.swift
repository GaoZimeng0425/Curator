import SwiftUI

// MARK: - 站点图标（favicon → 同款芯片字母兜底）

//
// 先读本地缓存（~/Library/Caches/Curator/logos），没有就惰性抓 /favicon.ico；
// 抓不到/离线 → 字母兜底。真图与兜底共用同一个浅底芯片组件：
// 底色与多数站点深色 logo 有对比，字母用深字——看起来是同一个组件而不是两种东西。

struct SiteLogoView: View {
    let host: String?
    var size: CGFloat = 18

    @State private var cachedURL: URL?

    var body: some View {
        // 无 URL（手录条目）→ 不渲染占位徽标
        if host == nil {
            EmptyView()
        } else {
            logo
        }
    }

    private var logo: some View {
        Group {
            if let url = cachedURL, let image = NSImage(contentsOf: url) {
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
            guard let host else { return }
            if let cached = LogoStore.shared.cachedLogoURL(host: host) {
                cachedURL = cached
                return
            }
            cachedURL = await LogoStore.shared.ensure(host: host)
        }
        .accessibilityHidden(true)
    }

    private var letter: String {
        host?.first.map { String($0).uppercased() } ?? "?"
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
