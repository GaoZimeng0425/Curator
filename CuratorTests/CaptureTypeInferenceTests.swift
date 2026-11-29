@testable import Curator
import XCTest

// MARK: - 类型识别纯函数（BR2.1 / W3 / AC1.1.2）

/// 纯函数直测：识别只做预填没有任何失败态，输入输出全枚举即可钉死优先级。
/// 为什么零 IO：识别跑在面板每次输入路径上，任何网络/磁盘等待都会顶掉 NFR2 的 300ms 预算。
@MainActor final class CaptureTypeInferenceTests: XCTestCase {
    /// suggestedType 优先：调用方（扩展识别结果）已知类型时直传，启发式不做二次猜测。
    func testSuggestedTypeTakesPrecedenceOverHeuristics() {
        let payload = CapturePayload(
            source: .url,
            value: "https://youtube.com/watch?v=abc",
            suggestedType: .product
        )
        XCTAssertEqual(CaptureTypeInference.infer(payload), .product)
    }

    /// 视频域名清单命中 → videoLink：主站与 youtu.be 短链同判。
    func testVideoDomainListMatchesVideoLink() {
        let youTube = CapturePayload(source: .url, value: "https://www.youtube.com/watch?v=abc")
        let shortLink = CapturePayload(source: .url, value: "https://youtu.be/abc")
        let bilibili = CapturePayload(source: .url, value: "https://www.bilibili.com/video/BV1xx")
        XCTAssertEqual(CaptureTypeInference.infer(youTube), .videoLink)
        XCTAssertEqual(CaptureTypeInference.infer(shortLink), .videoLink)
        XCTAssertEqual(CaptureTypeInference.infer(bilibili), .videoLink)
    }

    /// 清单外视频站点兜底 article：启发式宁可保守归文章也不猜视频（用户可改）。
    func testUnlistedVideoSiteFallsBackToArticle() {
        let payload = CapturePayload(source: .url, value: "https://some-unknown-tv-site.com/watch/abc")
        XCTAssertEqual(CaptureTypeInference.infer(payload), .article)
    }

    /// 普通 URL → article：无任何启发式命中时的默认归属。
    func testPlainURLInfersArticle() {
        let payload = CapturePayload(source: .url, value: "https://example.com/post/how-to")
        XCTAssertEqual(CaptureTypeInference.infer(payload), .article)
    }

    /// imageData → designImage：图片来源固定归设计图（BR2.7 挂点的前置识别）。
    func testImageBytesInferDesignImage() {
        let payload = CapturePayload(source: .imageData, value: "", imageBytes: Data([0x89]))
        XCTAssertEqual(CaptureTypeInference.infer(payload), .designImage)
    }

    /// name → techStack：手录名称只服务技术栈场景（US1.6）。
    func testNameInfersTechStack() {
        let payload = CapturePayload(source: .name, value: "我的自托管栈")
        XCTAssertEqual(CaptureTypeInference.infer(payload), .techStack)
    }

    /// GitHub 仓库页 → product：库里存量 GitHub 条目就是「产品」。仓库下的文件页仍归这个仓库；
    /// GitHub 自己的功能页、个人页不是仓库，照旧归文章。
    func testGitHubRepoPageInfersProduct() {
        XCTAssertEqual(inferred("https://github.com/apple/swift-argument-parser"), .product)
        XCTAssertEqual(inferred("https://github.com/apple/swift-argument-parser/blob/main/README.md"), .product, "仓库里的文件页仍归这个仓库")
        XCTAssertEqual(inferred("https://github.com/features/actions"), .article, "功能页不是仓库")
        XCTAssertEqual(inferred("https://github.com/apple"), .article, "个人页不是仓库")
    }

    /// Product Hunt 产品页 → product：与库里存量 PH 条目同一种类型。
    func testProductHuntProductPageInfersProduct() {
        XCTAssertEqual(inferred("https://www.producthunt.com/products/linear"), .product)
        XCTAssertEqual(inferred("https://www.producthunt.com/posts/some-launch"), .product)
    }

    /// Product Hunt 首页是榜单，不是产品条目 → article。
    func testProductHuntHomePageInfersArticle() {
        XCTAssertEqual(inferred("https://www.producthunt.com/"), .article)
    }

    private func inferred(_ url: String) -> ItemType {
        CaptureTypeInference.infer(CapturePayload(source: .url, value: url))
    }
}
