import CoreGraphics
import Foundation

// MARK: - 正文里的图：哪些能放大、点了报什么（脚本 + 解析）

//
// 脚本由应用注入、跑在隔离世界（与量高脚本同一个），内容 JS 照旧关闭、CSP 不放宽。
// 「算不算图」只在脚本里判一次：光标与拦点击都要当场知道，等不及问应用。
// 网页传回来的地址不可信：应用侧再校验一遍，只收 http(s)。

/// 正文里一张能放大的图
nonisolated struct BodyImage: Equatable {
    let image: ViewerImage
    /// 在正文 WebView 里的方框（左上角原点）
    let frame: CGRect
}

nonisolated enum MarkdownBodyImages {
    /// 点图回报的消息通道名（WKScriptMessageHandler）
    static let messageName = "curatorBodyImage"
    /// 显示高度或宽度小于它的是徽章和图标，不算图：没有放大，带链接的照旧打开链接。
    /// 还没加载好的、没加载出来的也不能放大（加载状态见 MarkdownImageLoading）
    static let minimumSide = 48

    /// 隔离世界里的入口：
    /// - `list()`：此刻能放大的图，按出现顺序；
    /// - `present(n)`：大图开着——正文不再响应鼠标（光标不被底下的链接改掉），第 n 张先藏起来（-1 = 不藏）；
    /// - `dismiss()`：大图收了，恢复原样。
    static let script = """
    (() => {
      const root = document.getElementById('\(MarkdownHTML.rootID)');
      if (!root) { return; }
      const address = (img) => img.currentSrc || img.src;
      const zoomable = (img) => {
        if (!window.curatorImageLoading.isLoaded(img)) { return false; }
        const box = img.getBoundingClientRect();
        return box.width >= \(minimumSide) && box.height >= \(minimumSide) && /^https?:/i.test(address(img));
      };
      const all = () => [...root.querySelectorAll('img')];
      const list = () => {
        const found = [];
        let heading = '';
        let number = -1;
        for (const node of root.querySelectorAll('h1, h2, h3, h4, h5, h6, img')) {
          if (node.tagName !== 'IMG') {
            heading = node.textContent.trim() || heading;
            continue;
          }
          number += 1;
          if (!zoomable(node)) { continue; }
          const box = node.getBoundingClientRect();
          const link = node.closest('a[href]');
          found.push({
            number, heading, src: address(node), alt: node.alt, href: link ? link.href : '',
            x: box.x, y: box.y, width: box.width, height: box.height,
          });
        }
        return found;
      };
      let hidden = null;
      const reveal = () => {
        if (hidden) { hidden.style.visibility = ''; }
        hidden = null;
      };
      const page = document.documentElement.style;
      window.curatorImages = {
        list,
        present: (number) => {
          reveal();
          hidden = all()[number] ?? null;
          if (hidden) { hidden.style.visibility = 'hidden'; }
          page.pointerEvents = 'none';
          page.cursor = 'default';
        },
        dismiss: () => {
          reveal();
          page.pointerEvents = '';
          page.cursor = '';
        },
      };
      root.addEventListener('mouseover', (event) => {
        const img = event.target;
        if (img.tagName === 'IMG') { img.style.cursor = zoomable(img) ? 'zoom-in' : ''; }
      });
      root.addEventListener('click', (event) => {
        const img = event.target;
        if (img.tagName !== 'IMG' || !zoomable(img)) { return; }
        event.preventDefault();
        event.stopPropagation();
        window.webkit.messageHandlers.\(messageName).postMessage({ number: all().indexOf(img), images: list() });
      }, true);
    })();
    """

    /// 点图消息 → 点中的那张 + 此刻的全部图；点中的那张没通过校验就整条作废
    static func click(from payload: Any, documentURL: URL?, base: URL?) -> (clicked: BodyImage, all: [BodyImage])? {
        guard let message = payload as? [String: Any], let number = message["number"] as? Int else { return nil }
        let all = images(from: message["images"], documentURL: documentURL, base: base)
        guard let clicked = all.first(where: { $0.image.place == .body(number) }) else { return nil }
        return (clicked, all)
    }

    /// `list()` 的结果 → 能放大的图。地址不是 http(s) 的丢掉；链接与「直接点它」走同一套裁决，打开的是同一个地址
    static func images(from payload: Any?, documentURL: URL?, base: URL?) -> [BodyImage] {
        guard let entries = payload as? [[String: Any]] else { return [] }
        return entries.compactMap { entry in
            guard
                let number = entry["number"] as? Int,
                let url = webAddress(entry["src"]),
                let frame = frame(of: entry)
            else { return nil }
            let caption = ImageGallery.caption(
                alt: entry["alt"] as? String ?? "",
                heading: entry["heading"] as? String ?? "",
                url: url
            )
            let link = webAddress(entry["href"]).flatMap { externalLink($0, documentURL: documentURL, base: base) }
            return BodyImage(
                image: ViewerImage(url: url, place: .body(number), displaySize: frame.size, caption: caption, link: link),
                frame: frame
            )
        }
    }

    private static func webAddress(_ value: Any?) -> URL? {
        guard
            let text = value as? String,
            let url = URL(string: text),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            url.host?.isEmpty == false
        else { return nil }
        return url
    }

    private static func frame(of entry: [String: Any]) -> CGRect? {
        let sides = ["x", "y", "width", "height"].compactMap { (entry[$0] as? NSNumber)?.doubleValue }
        guard sides.count == 4, sides.allSatisfy(\.isFinite), sides[2] > 0, sides[3] > 0 else { return nil }
        return CGRect(x: sides[0], y: sides[1], width: sides[2], height: sides[3])
    }

    private static func externalLink(_ url: URL, documentURL: URL?, base: URL?) -> URL? {
        let decision = MarkdownHTML.navigationDecision(
            url: url,
            isLinkActivation: true,
            isPendingDocumentLoad: false,
            documentURL: documentURL,
            base: base
        )
        guard case let .openExternally(target) = decision else { return nil }
        return target
    }
}
