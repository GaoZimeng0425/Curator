import SwiftUI

// MARK: - 站点图标（favicon → 字母徽标兜底）

//
// 先读本地缓存（~/Library/Caches/Curator/logos），没有就惰性抓 /favicon.ico；
// 抓不到/离线 → 域名确定性字母徽标（纯本地，永远有图）。零第三方服务。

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
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .fill(Color(red: 0.93, green: 0.93, blue: 0.95))
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.18)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.15, style: .continuous))
                }
                .frame(width: size, height: size)
            } else {
                monogram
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

    private var monogram: some View {
        let letter = host?.first.map { String($0).uppercased() } ?? "?"
        return RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
            .fill(Design.Palette.monogramFill)
            .frame(width: size, height: size)
            .overlay(
                Text(letter)
                    .font(.system(size: size * 0.56, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            )
    }
}
