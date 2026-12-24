@testable import Curator
import JavaScriptCore
import WebKit
import XCTest

/// 正文图的加载状态：真 WebView（内容 JS 关着），图从回环小服务器取
@MainActor
final class MarkdownImageLoadingTests: XCTestCase {
    private var server: ImageStubServer?

    override func tearDown() async throws {
        server?.stop()
    }

    // MARK: 要不要占位（纯函数）

    func testWhichImagesGetAPlaceholder() throws {
        let context = try XCTUnwrap(JSContext())
        let rule = try XCTUnwrap(context.evaluateScript(MarkdownImageLoading.placeholderRule))
        func box(_ address: String, width: Double? = nil, height: Double? = nil, alone: Bool = true) -> String? {
            rule.call(withArguments: [[
                "address": address, "width": width ?? NSNull(), "height": height ?? NSNull(), "alone": alone, "column": 572,
            ] as [String: Any]])?.toString()
        }
        let shot = "https://a.example/shot.png"
        XCTAssertEqual(box(shot), "wide", "单独成段的大图")
        XCTAssertEqual(box(shot, alone: false), "", "一行里挤着的不占位")
        XCTAssertEqual(box(shot, width: 600), "fit")
        XCTAssertEqual(box(shot, height: 200), "fit")
        XCTAssertEqual(box(shot, width: 280, alone: false), "", "一行放得下两张")
        XCTAssertEqual(box(shot, width: 400, alone: false), "fit", "宽过半栏，实际自己占一行")
        XCTAssertEqual(box("https://img.shields.io/x.svg", width: 400, alone: false), "", "徽章写了宽也不占位")
        XCTAssertEqual(box(shot, width: 300, height: 200, alone: false), "own", "写全了的，挤在一行也按写明的占")
        XCTAssertEqual(box(shot, width: 47), "", "小图标")
        XCTAssertEqual(box(shot, width: 90, height: 20), "", "写明尺寸的徽章")
        XCTAssertEqual(box("data:image/png;base64,AAAA"), "", "不用下载的")
        XCTAssertEqual(box(""), "")
    }

    func testALoneBadgeIsRecognizedByItsAddress() throws {
        let context = try XCTUnwrap(JSContext())
        let rule = try XCTUnwrap(context.evaluateScript(MarkdownImageLoading.placeholderRule))
        func box(_ address: String) -> String? {
            rule.call(withArguments: [[
                "address": address, "width": NSNull(), "height": NSNull(), "alone": true, "column": 572,
            ] as [String: Any]])?.toString()
        }
        for badge in [
            "https://img.shields.io/npm/v/x.svg?style=flat", "https://badge.fury.io/js/x.png",
            "https://github.com/o/r/actions/workflows/ci.yml/badge.svg", "https://codecov.io/gh/o/r/branch/main/graph/badge.svg?token=x",
            "https://travis-ci.org/o/r.svg?branch=main", "https://dev.azure.com/o/p/_apis/build/status/x",
        ] {
            XCTAssertEqual(box(badge), "", badge)
        }
        for picture in [
            "https://raw.githubusercontent.com/o/r/HEAD/badges/shot.png", "https://a.example/architecture.svg",
            "https://circleci.com/blog/media/cover.png", "https://a.example/badger.jpg",
        ] {
            XCTAssertEqual(box(picture), "wide", picture)
        }
    }

    // MARK: 占位多大（版心 572 宽）

    func testPlaceholderSizes() async throws {
        let page = try await page("""
        ![单独一张]($/held.png)

        <p><img src="$/held.png" width="200"></p>

        <p><img src="$/held.png" width="300" height="80"></p>

        <img src="$/held.png" width="400">

        <img src="$/held.png" width="80%">

        [![带链接]($/held.png)](https://a.example)

        文字夹着 ![小图]($/held.png) 的一行

        ![一]($/held.png) ![二]($/held.png)
        ![三]($/held.png)

        | 图 |
        | --- |
        | ![格子里]($/held.png) |

        <div align="center"><h1>标题</h1><img src="$/held.png"><br>说明</div>
        """)
        let boxes = await page.run("""
        [...document.images].map((img) => {
          const { width, height } = img.getBoundingClientRect();
          return img.dataset.curatorImage ? `${Math.round(width)}x${Math.round(height)}` : '';
        })
        """) as? [String]
        XCTAssertEqual(boxes, [
            "572x299", "200x105", "300x80", "400x209", "458x240", "572x299",
            "", "", "", "", "",
            "572x299",
        ])
    }

    func testRowOfBadgesKeepsItsHeightBeforeAndAfterLoading() async throws {
        let badge = ImageStubServer.Reply.held(width: 90, height: 20)
        let page = try await page("""
        [![ci]($/1.png)](https://ci.example) [![npm]($/2.png)](https://npm.example)
        [![docs]($/3.png)](https://docs.example)
        """, replies: ["/1.png": [badge], "/2.png": [badge], "/3.png": [badge]])
        let height = "document.querySelector('p').getBoundingClientRect().height"
        let early = await page.run(height) as? Double
        let before = try XCTUnwrap(early)
        XCTAssertLessThan(before, 30, "还是一行字的高度")
        await release(page, until: "[...document.images].every((img) => img.naturalWidth === 90)")
        let late = await page.run(height) as? Double
        let after = try XCTUnwrap(late)
        XCTAssertEqual(after, before, accuracy: 6, "出图后没有明显跳动")
    }

    // MARK: 加载中 → 出图

    func testPlaceholderGivesWayToThePicture() async throws {
        let page = try await page("[![流程图]($/held.png)](https://a.example/page)")
        var heights: [CGFloat] = []
        page.coordinator.onHeightChange = { heights.append($0) }
        let look = """
        ((img) => [
          img.dataset.curatorImage ?? '', img.getAttribute('aria-label') ?? '',
          getComputedStyle(img).backgroundImage === 'none',
        ])(document.images[0])
        """
        let loading = await page.run(look) as? [AnyHashable]
        XCTAssertEqual(loading, ["loading", "流程图，图片加载中", false])
        await page.run("document.images[0].click()")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(page.clicks.isEmpty, "还没加载好，不打开大图")
        XCTAssertTrue(page.openedLinks.isEmpty)

        await release(page, until: "document.images[0].naturalWidth > 0 && !document.images[0].dataset.curatorImage")
        let loaded = await page.run(look) as? [AnyHashable]
        XCTAssertEqual(loaded, ["", "", true], "底下不留转圈，读屏说明还原")
        let size = await page.run("[document.images[0].width, document.images[0].height]") as? [Int]
        XCTAssertEqual(size, [400, 100])
        await page.wait { heights.last.map { $0 < 140 } ?? false }
        await page.click(image: 0)
        XCTAssertEqual(page.clicks.first?.clicked.displaySize, CGSize(width: 400, height: 100), "加载好了才能放大")
    }

    /// 直接拨动画的时间线看，不靠真等
    func testSpinnerStaysHiddenForTheFirst120Milliseconds() async throws {
        let page = try await page("![单独一张]($/held.png)")
        let sizes = await page.run("""
        ((img) => {
          const [appearing] = img.getAnimations();
          appearing.pause();
          return [0, 119, 120].map((time) => {
            appearing.currentTime = time;
            return parseFloat(getComputedStyle(img).backgroundSize);
          });
        })(document.images[0])
        """) as? [Double]
        XCTAssertEqual(sizes, [0, 0, 16])
    }

    // MARK: 失败 → 重试

    func testClickingAFailedImageLoadsItAgain() async throws {
        let replies: [ImageStubServer.Reply] = [.status(503), .picture(width: 400, height: 100)]
        let page = try await page("""
        <a href="https://a.example/page"><img src="$/a.png" alt="流程图"></a>

        <picture><source srcset="$/b.png"><img src="$/unused.png"></picture>
        """, replies: ["/a.png": replies, "/b.png": replies])
        await settle(page, "[...document.images].every((img) => img.dataset.curatorImage === 'failed')")
        let look = await page.run("""
        ((img) => [
          img.getAttribute('aria-label'), img.getAttribute('role'), Math.round(img.getBoundingClientRect().height),
        ])(document.images[0])
        """)
        XCTAssertEqual(look as? [AnyHashable], ["流程图，图没加载出来，点一下重试", "button", 299], "占位大小不变")

        await page.run("[...document.images].forEach((img) => img.click())")
        await settle(page, "[...document.images].every((img) => img.naturalWidth === 400 && !img.dataset.curatorImage)")
        XCTAssertTrue(page.clicks.isEmpty, "点的是重试，不打开大图")
        XCTAssertTrue(page.openedLinks.isEmpty, "也不打开链接")
        XCTAssertEqual(server?.requestCount("/a.png"), 2)
        XCTAssertEqual(server?.requestCount("/b.png"), 2)
        XCTAssertEqual(server?.requestCount("/unused.png"), 0, "用不上的那张不去取")
    }

    func testFailedBadgeStillOpensItsLink() async throws {
        let page = try await page("[![ci]($/1.png)](https://ci.example/run) [![npm]($/2.png)](https://npm.example)")
        await settle(page, "[...document.images].every((img) => img.complete)")
        await page.click(image: 0)
        XCTAssertEqual(page.openedLinks.map(\.?.absoluteString), ["https://ci.example/run"])
    }

    // MARK: 摆放

    /// 正文里的 $ 换成服务器地址；没另外交代的 /held.png 一直压着，别的 404
    private func page(_ markdown: String, replies: [String: [ImageStubServer.Reply]] = [:]) async throws -> MarkdownPage {
        let server = try ImageStubServer(["/held.png": [.held(width: 400, height: 100)]].merging(replies) { $1 })
        self.server = server
        let page = MarkdownPage(markdown.replacingOccurrences(of: "$", with: server.address), stubsImages: false)
        await settle(page, "document.images.length > 0 && !!window.curatorImageLoading")
        return page
    }

    private func settle(_ page: MarkdownPage, _ condition: String, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0 ..< 200 {
            if await page.run(condition) as? Bool == true {
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("等了 10 秒还不成立：\(condition)", file: file, line: line)
    }

    /// 放行压着的图；请求可能还在路上，所以隔一会儿放一次
    private func release(_ page: MarkdownPage, until condition: String) async {
        for _ in 0 ..< 40 {
            server?.release()
            if await page.run(condition) as? Bool == true {
                return
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        await settle(page, condition)
    }
}
