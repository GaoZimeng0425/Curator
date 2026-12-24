import AppKit
import Kingfisher
import SwiftUI

// MARK: - 图片组件：SwiftUI 里的远程图都走它（requirements §5.7「图片」）

//
// 2026-12-24 用户：「是不是应该有个独立的 image 组件来处理所有的图片?」封面、网格卡片、列表缩略图、来源目录、
// 视频封面此前各写各的 KFImage，加载中有的空白、有的画站点图标，分不出是在加载还是没有图。
// 三种状态：加载中转圈；失败或没有图画 fallback；出图。占位的大小、底色、圆角由外面给，三种状态下都不变。
// 下载 / 缩图 / 内存 + 磁盘缓存交给 Kingfisher；页面类图源先找图片地址（PreviewImageResolver），找的时候也算加载中。
// 正文图在 WebView 里（MarkdownImageLoading），大图页取的是原图（ImageViewer），都不走这里。

/// 取回来的图
struct LoadedPicture {
    let image: NSImage
    let url: URL?
}

struct LoadingImage<Fallback: View>: View {
    /// nil = 没有图
    let source: PreviewSource?
    /// 缩到多大（点，按屏幕倍率折成像素）：原图动辄一两 MB，缩完解码快、缓存小
    let fitting: CGSize
    var spinner: ControlSize = .small
    /// 转圈与 fallback 离正中往下挪多少（视频封面正中是播放键）
    var statusOffset: CGFloat = 0
    /// 新下载的图淡入多久
    var fade: TimeInterval = 0
    var onPicture: (LoadedPicture) -> Void = { _ in }
    var onPhase: (ImagePhase) -> Void = { _ in }
    /// 失败或没有图时画什么；拿到的闭包 = 重新取一次
    @ViewBuilder let fallback: (_ retry: @escaping () -> Void) -> Fallback

    var body: some View {
        // 换了图源就是另一张图，状态从头来
        LoadingImageContent(configuration: self)
            .id(source)
    }
}

private struct LoadingImageContent<Fallback: View>: View {
    let configuration: LoadingImage<Fallback>

    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.previewImageResolver) private var resolver
    /// 交给 Kingfisher 的图源；页面类图源要先解析出图片地址
    @State private var resolved: Kingfisher.Source?
    @State private var phase: ImagePhase

    init(configuration: LoadingImage<Fallback>) {
        self.configuration = configuration
        // 地址已知（本地 / 封面 / 解析过的页面）就同步给出：卡片滚回屏内直接命中 Kingfisher 内存缓存
        _resolved = State(initialValue: configuration.source.flatMap(PreviewURLMemo.shared.immediate(for:)))
        _phase = State(initialValue: configuration.source == nil ? .unavailable : .loading)
    }

    var body: some View {
        Color.clear
            .overlay { picture }
            .clipped()
            .overlay { status.offset(y: configuration.statusOffset) }
            // 滚走再滚回来（懒加载列表留着状态）：上次没取回来的再取一次，断网时滚过的缩略图才恢复得了；坏地址不重取
            .onAppear { phase = phase.afterRetry }
            .task { await findAddress() }
            .onChange(of: phase, initial: true) { _, phase in
                configuration.onPhase(phase)
            }
    }

    @ViewBuilder
    private var picture: some View {
        // 失败后撤掉、重试时再放回来：放回来的是新的一次请求
        if let resolved, phase == .loading || phase.isLoaded {
            KFImage(source: resolved)
                .setProcessor(DownsamplingImageProcessor(size: configuration.fitting))
                .scaleFactor(NSScreen.main?.backingScaleFactor ?? 2)
                .cancelOnDisappear(true)
                .fade(duration: reducesMotion ? 0 : configuration.fade)
                .onSuccess { result in
                    configuration.onPicture(LoadedPicture(image: result.image, url: resolved.url))
                    phase = .received(result.image.size)
                }
                .onFailure { phase = phase.afterFailure($0) }
                .resizable()
                .scaledToFill()
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .loading: LoadingSpinner(size: configuration.spinner)
        case .loaded: EmptyView()
        case .failed, .unavailable: configuration.fallback { phase = phase.afterRetry }
        }
    }

    private func findAddress() async {
        guard resolved == nil, case let .page(page) = configuration.source else { return }
        let url = await resolver.imageURL(forPage: page)
        PreviewURLMemo.shared.remember(page: page, imageURL: url)
        guard !Task.isCancelled else { return }
        if let url {
            resolved = .network(url)
        } else {
            phase = .unavailable
        }
    }
}

extension EnvironmentValues {
    /// 页面 → 图片地址；测试换成不联网、不写真实缓存的那一份
    @Entry var previewImageResolver = PreviewImageResolver.shared
}

/// 图片加载时的转圈：晚一点才出，从缓存里取图时不会一闪一闪
struct LoadingSpinner: View {
    var size: ControlSize = .small
    @State private var isVisible = false

    var body: some View {
        ProgressView()
            .controlSize(size)
            .accessibilityLabel(ImageStatusText.loading)
            .opacity(isVisible ? 1 : 0)
            .task {
                try? await Task.sleep(for: .seconds(Design.Metrics.imageSpinnerDelay))
                isVisible = !Task.isCancelled
            }
    }
}

/// 图没加载出来时铺满占位的那行字，点哪儿都是重试
struct RetryHint: View {
    let retry: () -> Void

    var body: some View {
        Button(action: retry) {
            Text(ImageStatusText.retry)
                .font(Design.Font.caption)
                .foregroundStyle(Design.Palette.inkSecondary)
                .multilineTextAlignment(.center)
                .padding(Design.Spacing.sm)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .accessibilityIdentifier("image-retry")
    }
}

// MARK: - 缩略图（网格卡片、中栏索引行、来源目录卡片）：加载中转小圈，失败或没有图画站点图标

struct LinkPreviewImage: View {
    let source: PreviewSource?
    let host: String?
    /// 宽高比与站点图标尺寸：网格卡片用默认值；中栏索引行的小缩略图（2026-11-26 方向 3）传自己的
    var aspect: CGFloat = Design.Metrics.gridImageAspect
    var logoSize: CGFloat = Design.Metrics.gridPlaceholderLogoSize
    /// 封面成功披露（u2 新增，评审 R-01）：出图时触发一次，缓存命中同样算；加载中 / 失败不触发（US5.1/AC5.1.2）
    var onLoaded: (() -> Void)?

    var body: some View {
        Rectangle()
            .fill(.fill.quaternary)
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                LoadingImage(
                    source: source,
                    fitting: Self.fitting,
                    spinner: .mini,
                    fade: Design.Metrics.gridImageFadeDuration,
                    onPhase: { phase in
                        if phase.isLoaded {
                            onLoaded?()
                        }
                    },
                    fallback: { _ in SiteLogoView(host: host, size: logoSize) }
                )
            }
            // 卡片与行自己有整句的读屏说明，缩略图不单独念
            .accessibilityHidden(true)
    }

    /// 按卡片最大宽度缩图
    private static let fitting = CGSize(
        width: Design.Metrics.gridCardMaxWidth,
        height: Design.Metrics.gridCardMaxWidth / Design.Metrics.gridImageAspect
    )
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
