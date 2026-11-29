import AppKit
import Kingfisher
import SwiftUI

// MARK: - 网格卡片（预览图 / 标题 / 摘要 / 站点脚行；悬停不变色，只有选中改底）

//
// 标题与摘要各保留两行高度（reservesSpace）：同一行卡片等高、文字基线对齐，网格不参差。
// Equatable：点选只重算新旧两张卡（与列表卡同一手法）。

struct WikiGridCard: View, Equatable {
    @Environment(\.controlActiveState) private var activeState
    @Environment(WikiCaptureService.self) private var captureService

    let item: WikiItem
    /// 本地图片的绝对路径（item.image 相对资料库根，由网格解析好传入）
    let localImage: URL?
    let isSelected: Bool
    let onOpen: (URL) -> Void
    let onToggleStar: () -> Void
    let onSelect: () -> Void
    let onCopy: (URL) -> Void
    let onDelete: () -> Void

    /// 封面成功状态（u2 新增披露，评审 R-01：LinkPreviewImage 原无成功回调）：
    /// KFImage 成功置图后置真，是时长角标显隐判据之一（US5.1/PR5.1）
    @State private var imageLoaded = false

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item && lhs.isSelected == rhs.isSelected
    }

    private var pageURL: URL? {
        item.url.flatMap(URL.init(string:))
    }

    private var host: String? {
        pageURL?.host
    }

    private var summary: String {
        item.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// 卡片图源（onLoaded 输入与图源变更重置共用同一取值，避免两处分叉）
    private var previewSource: PreviewSource? {
        PreviewSource.forItem(image: localImage, cover: item.cover, page: pageURL)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Design.Radius.gridCard, style: .continuous)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinkPreviewImage(
                source: previewSource,
                host: host,
                onLoaded: { imageLoaded = true }
            )
            // 时长角标（US5.1）：封面右下 8pt 内缩；显隐判据在 DurationBadge.shouldShow 单源（AC5.1.2）
            .overlay(alignment: .bottomTrailing) {
                DurationBadgeView(durationLabel: item.durationLabel, imageLoaded: imageLoaded)
                    .padding(Design.Metrics.durationBadgeInset)
            }
            VStack(alignment: .leading, spacing: Design.Metrics.cardInnerSpacing) {
                Text(item.title)
                    .font(Design.Font.cardTitle)
                    .foregroundStyle(Design.Palette.ink)
                    .lineLimit(2, reservesSpace: true)
                Text(summary)
                    .font(Design.Font.cardSummary)
                    .foregroundStyle(Design.Palette.inkSecondary)
                    .lineLimit(2, reservesSpace: true)
                footer
            }
            .padding(Design.Spacing.md)
        }
        .background(cardShape.fill(cardFill))
        .clipShape(cardShape)
        .overlay(cardShape.stroke(cardBorder, lineWidth: Design.Metrics.hairlineWidth))
        .contentShape(cardShape)
        // 图源变更（如 agent 补/清 cover）：旧图的成功状态对新图不再可信，重置后
        // 待新图 onLoaded 再置真（评审 N-02：防角标悬挂于占位图，违 AC5.1.2）
        .onChange(of: previewSource) { _, _ in
            imageLoaded = false
        }
        // 单击选中、双击打开：按系统点击计数分派（一套手势，单击不等双击超时）
        .onTapGesture {
            if NSApp.currentEvent?.clickCount == 2 {
                if let pageURL {
                    onOpen(pageURL)
                }
            } else {
                onSelect()
            }
        }
        .contextMenu {
            if let pageURL {
                Button("打开原链接") { onOpen(pageURL) }
                Button("拷贝链接") { onCopy(pageURL) }
            }
            Button(item.starred ? "取消星标" : "星标") { onToggleStar() }
            // 没正文的条目：就地补正文（2026-11-27 用户追加「重新收集」）
            RecollectAction.menuItem(for: item, capture: captureService)
            Divider()
            Button("删除", role: .destructive) { onDelete() }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isSelected ? "已选中" : "")
        .accessibilityAction { onSelect() }
        .accessibilityIdentifier("wiki-card-\(item.id)")
    }

    private var footer: some View {
        HStack(spacing: Design.Spacing.sm) {
            SiteLogoView(host: host, size: Design.Metrics.gridFooterLogoSize)
            Text(host ?? item.site ?? item.type.title)
                .font(Design.Font.cardMeta)
                .foregroundStyle(Design.Palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: Design.Spacing.xs)
            if let status = item.status {
                Circle()
                    .fill(status.ledColor)
                    .frame(width: Design.Metrics.ledSize, height: Design.Metrics.ledSize)
                    .accessibilityLabel("状态：\(status.title)")
            }
            Button(action: onToggleStar) {
                Image(systemName: item.starred ? "star.fill" : "star")
                    .font(Design.Font.star)
                    .foregroundStyle(item.starred ? Design.Palette.star : Design.Palette.inkTertiary)
                    .frame(width: Design.Metrics.starHitSize, height: Design.Metrics.starHitSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.starred ? "取消星标" : "星标")
        }
    }

    private var cardFill: Color {
        if isSelected {
            return activeState != .inactive ? Design.Palette.selection : Design.Palette.selectionInactive
        }
        return Design.Palette.raised
    }

    private var cardBorder: Color {
        if isSelected {
            return activeState != .inactive ? Design.Palette.accent.opacity(0.5) : Design.Palette.hairlineStrong
        }
        return Design.Palette.hairline
    }

    private var accessibilityLabel: String {
        var parts = [item.title]
        if !summary.isEmpty {
            parts.append(summary)
        }
        if let status = item.status {
            parts.append("状态 \(status.title)")
        }
        parts.append(item.created.formatted(.dateTime.year().month().day()))
        return parts.joined(separator: "，")
    }
}

// MARK: - 预览图（Kingfisher 负责下载 / 缩图 / 内存 + 磁盘缓存；抓不到退回站点图标）

struct LinkPreviewImage: View {
    let source: PreviewSource?
    let host: String?
    /// 封面成功披露（u2 新增，评审 R-01：既有结构无此回调）：KFImage 成功置图时触发一次；
    /// 占位 / 失败不触发。可选、默认 nil——既有调用点零破坏
    var onLoaded: (() -> Void)?
    /// 宽高比与兜底站点图标尺寸：网格卡片用默认值；中栏索引行的小缩略图（2026-11-26 方向 3）传自己的
    var aspect: CGFloat = Design.Metrics.gridImageAspect
    var logoSize: CGFloat = Design.Metrics.gridPlaceholderLogoSize

    /// 交给 Kingfisher 的图源；页面类图源要先解析出图片地址
    @State private var resolved: Kingfisher.Source?

    init(
        source: PreviewSource?,
        host: String?,
        aspect: CGFloat = Design.Metrics.gridImageAspect,
        logoSize: CGFloat = Design.Metrics.gridPlaceholderLogoSize,
        onLoaded: (() -> Void)? = nil
    ) {
        self.source = source
        self.host = host
        self.aspect = aspect
        self.logoSize = logoSize
        self.onLoaded = onLoaded
        // 地址已知（本地 / 封面 / 解析过的页面）就同步给出：卡片滚回屏内直接命中 Kingfisher 内存缓存，不闪占位
        _resolved = State(initialValue: source.flatMap(PreviewURLMemo.shared.immediate(for:)))
    }

    var body: some View {
        Rectangle()
            .fill(.fill.quaternary)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                if let resolved {
                    KFImage(source: resolved)
                        .setProcessor(Self.downsampler)
                        .scaleFactor(NSScreen.main?.backingScaleFactor ?? 2)
                        .cancelOnDisappear(true)
                        .fade(duration: Design.Metrics.gridImageFadeDuration)
                        .placeholder { logo }
                        .onFailureView { logo }
                        // 成功才置发（US5.1/AC5.1.2）：缓存命中同样算成功；占位 / 失败路径不触发
                        .onSuccess { _ in
                            onLoaded?()
                        }
                        .resizable()
                        .scaledToFill()
                } else {
                    logo
                }
            }
            .clipped()
            .task(id: source) {
                // 图源变了（如 agent 刚写了 / 清了 cover）：换成新源
                guard let source else {
                    resolved = nil
                    return
                }
                if let known = PreviewURLMemo.shared.immediate(for: source) {
                    resolved = known
                    return
                }
                resolved = nil
                guard case let .page(page) = source else { return }
                let url = await PreviewImageResolver.shared.imageURL(forPage: page)
                PreviewURLMemo.shared.remember(page: page, imageURL: url)
                guard !Task.isCancelled, let url else { return }
                resolved = .network(url)
            }
            .accessibilityHidden(true)
    }

    private var logo: some View {
        SiteLogoView(host: host, size: logoSize)
    }

    /// 按卡片最大宽度缩图（Kingfisher 以最长边计、乘屏幕倍率）：原图动辄一两 MB，缩完解码快、缓存小
    private static let downsampler = DownsamplingImageProcessor(size: CGSize(
        width: Design.Metrics.gridCardMaxWidth,
        height: Design.Metrics.gridCardMaxWidth / Design.Metrics.gridImageAspect
    ))
}

// MARK: - 页面 → 图片地址的内存备忘（磁盘记录在 PreviewImageResolver）

@MainActor
final class PreviewURLMemo {
    static let shared = PreviewURLMemo()
    /// 值为 nil = 已确认页面没有预览图
    private var pages: [URL: URL?] = [:]

    func immediate(for source: PreviewSource) -> Kingfisher.Source? {
        switch source {
        case let .file(url): .provider(LocalFileImageDataProvider(fileURL: url))
        case let .image(url): .network(url)
        case let .page(page): pages[page].flatMap(\.self).map(Kingfisher.Source.network)
        }
    }

    func remember(page: URL, imageURL: URL?) {
        pages[page] = imageURL
    }
}

// MARK: - 状态灯颜色（网格卡片脚行）

extension ItemStatus {
    var ledColor: Color {
        switch self {
        case .wants: Design.Palette.statusWants
        case .tried: Design.Palette.statusTried
        case .using: Design.Palette.statusUsing
        case .abandoned: Design.Palette.statusAbandoned
        }
    }
}
