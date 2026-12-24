import Foundation

// MARK: - 正文图的加载状态：占位、转圈、失败点一下重试（requirements §5.7「图片」）

//
// 正文在 WebView 里，用不了 SwiftUI 的 LoadingImage；口径与它相同，样式取同一组令牌。
// 脚本由应用注入、跑在隔离世界，内容 JS 照旧关闭、CSP 不放宽（占位里的转圈和字是 data: 图，本来就放行）。
// 只给 <img> 加属性，不插元素：README 的排版、大图数「第几张」都不受影响。出图后属性全部拿掉，底下什么都不留。

nonisolated enum MarkdownImageLoading {
    /// 这张图要不要占位（纯函数，不碰页面）。输入：地址；写明的宽高（像素数，没写 = null）；同一行里是不是只有它；
    /// 版心多宽——写明的宽超过半栏，一行放不下第二张这么大的，也算自己占一行。输出：
    /// - ''：不占位——徽章、图标，以及一行里挤着的、没写全尺寸的图，照浏览器原样；
    /// - 'own'：宽高都写明了，就用写明的那块；
    /// - 'fit'：只写了一边，另一边按默认比例补；
    /// - 'wide'：什么都没写，占满一行、限高。
    static let placeholderRule = #"""
    (() => {
      const minimum = \#(MarkdownBodyImages.minimumSide);
      // 只发徽章的接口。没写尺寸的徽章单独成段时，只有看地址才认得出（与安卓端 BodyUrls.kt 同一份口径）
      const endpoints = [
        /^(img\.shields\.io|(flat\.)?badgen\.net|(img\.)?badgesize\.io|poser\.pugx\.org|david-dm\.org)\//,
        /^(komarev\.com\/ghpvc|circleci\.com\/gh|ci\.appveyor\.com\/api\/projects\/status|coveralls\.io\/repos)\//,
        /^(scrutinizer-ci\.com\/g|(app\.)?saucelabs\.com\/(buildstatus|browser-matrix)|app\.fossa\.(com|io)\/api\/projects)\//,
        /^hosted\.weblate\.org\/widgets?\//,
        /^godoc\.org\/.+\?status\.(svg|png)/,
        /^quay\.io\/repository\/.+\/status(\?|$)/,
        /^codecov\.io\/.+\/coverage\.svg/,
        /^(dev\.azure|[^./]+\.visualstudio)\.com\/.+\/_apis\/build\/status/,
        /^((www|api|app|secure)\.)?travis-ci\.(org|com)\/[^/]+\/[^/]+\.(svg|png)(\?|$)/,
      ];
      const named = (part) => part.toLowerCase().split(/[-_.]/).some((word) => word === 'badge' || word === 'badges');
      const isBadge = (address) => {
        const [, host, path, query] = /^https?:\/\/([^/?#]+)([^?#]*)(\?[^#]*)?/i.exec(address) ?? [];
        if (!host) { return false; }
        const plain = host.toLowerCase() + path + (query ?? '');
        if (named(host) || endpoints.some((pattern) => pattern.test(plain))) { return true; }
        // 真图片文件除外：可能是仓库里 badges/ 目录下的截图
        return !/\.(png|jpe?g|gif|webp|avif|bmp|heic|ico)$/i.test(path) && path.split('/').some(named);
      };
      return ({ address, width, height, alone, column }) => {
        if (!/^https?:/i.test(address)) { return ''; }
        if ((width ?? minimum) < minimum || (height ?? minimum) < minimum) { return ''; }
        if (width !== null && height !== null) { return 'own'; }
        const ownsRow = alone || (width ?? 0) * 2 > column;
        if (!ownsRow || isBadge(address)) { return ''; }
        return width === null && height === null ? 'wide' : 'fit';
      };
    })()
    """#

    /// 隔离世界里的入口：isLoaded(img) = 这张图此刻真的画出来了（没画出来的不能放大）。
    /// 要在看大图的脚本之前注入：没出图的占位先接住点击，失败的重取，加载中的不响应
    static let script = #"""
    (() => {
      const root = document.getElementById('\#(MarkdownHTML.rootID)');
      if (!root) { return; }
      const placeholder = \#(placeholderRule);
      const STATE = 'data-curator-image';
      const BOX = 'data-curator-box';
      const isLoaded = (img) => img.complete && img.naturalWidth > 0;
      window.curatorImageLoading = { isLoaded };

      // 首帧可能还没拿到列宽，先按正文最宽的算
      const column = root.clientWidth < 40 ? \#(Int(Design.Metrics.detailMaxWidth)) : root.clientWidth;
      // 写明的边长折成像素；高写成百分比等于没写
      const side = (written, styled, whole) => {
        const text = (styled || written || '').trim();
        if (/^\d+(\.\d+)?(px)?$/.test(text)) { return parseFloat(text); }
        return whole && /^\d+(\.\d+)?%$/.test(text) ? parseFloat(text) / 100 * whole : null;
      };
      const isInline = (node) => getComputedStyle(node).display.startsWith('inline');
      // 同一行里还有没有别的图或字：从图往两边走，碰到换行或块级元素为止
      const isAlone = (img) => {
        let block = img.parentElement;
        while (block !== root && isInline(block)) { block = block.parentElement; }
        if (/^T[DH]$/.test(block.tagName)) { return false; }
        const isBusy = (step) => {
          for (let node = img; node !== block; node = node.parentNode) {
            for (let next = node[step]; next; next = next[step]) {
              if (next.nodeType === Node.TEXT_NODE && next.data.trim()) { return true; }
              if (next.nodeType !== Node.ELEMENT_NODE || next.tagName === 'SOURCE') { continue; }
              if (next.tagName === 'BR' || !isInline(next)) { return false; }
              if (next.matches('img, video, svg') || next.querySelector('img, video, svg') || next.textContent.trim()) { return true; }
            }
          }
          return false;
        };
        return !isBusy('previousSibling') && !isBusy('nextSibling');
      };

      // 要占位的图 → 它的占位方式、README 自己写的 aria-label 与 role（出图后还回去）
      const managed = new Map();
      const restore = (img, name, value) => {
        if (value === null) { img.removeAttribute(name); } else { img.setAttribute(name, value); }
      };
      const show = (img, state, text) => {
        const { box, role } = managed.get(img);
        img.setAttribute(BOX, box);
        img.setAttribute(STATE, state);
        img.setAttribute('aria-label', [img.alt.trim(), text].filter(Boolean).join('，'));
        restore(img, 'role', state === 'loading' ? role : 'button');
      };
      const load = (img) => show(img, 'loading', '\#(ImageStatusText.loading)');
      const fail = (img) => {
        const { width } = img.getBoundingClientRect();
        show(img, width > 0 && width < \#(Int(Design.Metrics.bodyImageHintWidth)) ? 'failed-small' : 'failed', '\#(ImageStatusText.retry)');
      };
      const finish = (img) => {
        const { label, role } = managed.get(img);
        img.removeAttribute(STATE);
        img.removeAttribute(BOX);
        restore(img, 'aria-label', label);
        restore(img, 'role', role);
      };
      const settle = (img) => (isLoaded(img) ? finish(img) : fail(img));
      // 原样再设一遍地址，WebKit 会直接拿上次的失败来答；先全部拿掉再放回去才真的重新请求。
      // <picture> 的候选地址在 <source> 上，要一起换：先拿 <img> 自己的、最后才放回它，免得中途去取用不上的那张
      const retry = (img) => {
        load(img);
        const sources = img.closest('picture')?.querySelectorAll('source') ?? [];
        const addresses = [...sources, img].flatMap((node) =>
          ['srcset', 'src'].filter((name) => node.hasAttribute(name)).map((name) => [node, name, node.getAttribute(name)]));
        for (const [node, name] of addresses.toReversed()) { node.removeAttribute(name); }
        for (const [node, name, address] of addresses) { node.setAttribute(name, address); }
      };

      for (const img of root.querySelectorAll('img')) {
        img.removeAttribute(STATE);
        img.removeAttribute(BOX);
        const box = placeholder({
          address: img.currentSrc || img.src,
          width: side(img.getAttribute('width'), img.style.width, column),
          height: side(img.getAttribute('height'), img.style.height, null),
          alone: isAlone(img),
          column,
        });
        if (!box) { continue; }
        managed.set(img, { box, label: img.getAttribute('aria-label'), role: img.getAttribute('role') });
        if (img.complete) { settle(img); } else { load(img); }
      }
      for (const name of ['load', 'error']) {
        root.addEventListener(name, (event) => {
          if (managed.has(event.target)) { settle(event.target); }
        }, true);
      }
      root.addEventListener('click', (event) => {
        const img = event.target;
        if (!managed.has(img) || !img.hasAttribute(STATE)) { return; }
        event.preventDefault();
        event.stopImmediatePropagation();
        if (img.getAttribute(STATE) !== 'loading') { retry(img); }
      }, true);
    })();
    """#

    // MARK: 样式

    /// 占位的大小与底色三种状态下不变。加载中：图先挪出框外（收到一半的图不按占位的比例拉变形），转圈画在底上，
    /// 晚一点才出。失败：整张换成那行字，不出浏览器自带的破图标。
    static let style = """
    img[data-curator-image] {
      background: var(--image-base) center / 0 0 no-repeat;
      object-fit: none;
    }
    img[data-curator-box="fit"], img[data-curator-box="wide"] { aspect-ratio: \(Design.Metrics.gridImageAspect); }
    img[data-curator-box="wide"] { width: 100%; max-height: \(Int(Design.Metrics.detailCoverMaxHeight))px; }
    @keyframes curator-spinner-in {
      from { background-size: 0 0; }
      to { background-size: \(Int(Design.Metrics.bodyImageSpinnerSize))px \(Int(Design.Metrics.bodyImageSpinnerSize))px; }
    }
    img[data-curator-image="loading"] {
      object-position: 100000px 0; cursor: default;
      background-image: var(--image-spinner);
      animation: curator-spinner-in \(Int(Design.Metrics.imageSpinnerDelay * 1000))ms step-end forwards;
    }
    img[data-curator-image^="failed"] { content: var(--image-retry); cursor: pointer; }
    img[data-curator-image="failed-small"] { content: var(--image-retry-small); }
    """

    /// 随深浅色变的那几个值（主题 CSS 的 :root 里用）
    static func variables(base: String, spinner: String, text: String) -> String {
        """
        --image-base: \(base); --image-spinner: \(url(spinnerPicture(color: spinner)));
        --image-retry: \(url(textPicture(ImageStatusText.retry, color: text)));
        --image-retry-small: \(url(textPicture(ImageStatusText.retryShort, color: text)));
        """
    }

    /// 与系统转圈同一个样子：八瓣依次变淡。系统开了「减弱动态效果」它也照转，这里不另加别的动画
    private static func spinnerPicture(color: String) -> String {
        let petals = (0 ..< 8).map { index in
            """
            <rect x="7" y="0.5" width="2" height="4.5" rx="1" transform="rotate(\(index * 45) 8 8)" opacity="0.25">\
            <animate attributeName="opacity" values="1;0.25" dur="0.8s" begin="\(Double(index - 8) / 10)s" repeatCount="indefinite"/></rect>
            """
        }
        return """
        <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16" fill="\(color)">\(petals.joined())</svg>
        """
    }

    private static func textPicture(_ text: String, color: String) -> String {
        let width = Int(Design.Metrics.bodyImageHintWidth)
        let height = Int(Design.Metrics.bodyImageHintHeight)
        return """
        <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)"><text x="50%" y="14" text-anchor="middle" \
        font-family="-apple-system, PingFang SC, sans-serif" font-size="\(Int(Design.Metrics.bodyImageHintFontSize))" \
        fill="\(color)">\(text)</text></svg>
        """
    }

    private static func url(_ svg: String) -> String {
        "url(data:image/svg+xml;base64,\(Data(svg.utf8).base64EncodedString()))"
    }
}
