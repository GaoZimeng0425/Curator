import Foundation

/// 一条"某来源在某天收录了某项目"的记录,解析层的最小产物。
/// 同一项目的多次收录(跨源/跨天)是多个 ProjectEntry,由 Project 归并。
struct ProjectEntry: Identifiable, Hashable {
    let source: Source
    let name: String
    /// 主链接:macOS/Android 是 GitHub 仓库,PH 是产品页。
    let primaryURL: String
    let githubURL: String?
    let websiteURL: String?
    /// 详情标题里破折号后的那一小句。
    let tagline: String?
    /// 速览表"一句话"列。
    let oneLiner: String?
    let starDisplay: String?
    let starValue: Double?
    let lastUpdated: String?
    let votes: Int?
    let pricing: String?
    let summary: String?
    let highlights: String?
    let recentActivity: String?
    /// 日报作者写的"注意"事项(如 GitHub 是镜像)。
    let collectorNote: String?
    let whyFollow: String?
    let tags: [String]
    let collectedDate: Date?
    let fileName: String

    var key: String {
        URLNormalizer.key(primaryURL)
    }

    var id: String {
        "\(source.rawValue)|\(fileName)|\(key)"
    }

    var collectedLabel: String {
        guard let d = collectedDate else { return "" }
        return Self.dayFormatter.string(from: d)
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "MM-dd"
        return f
    }()

    /// 文件名里的日期是唯一可靠的收录日(日报文件可能晚于覆盖日期写就)。
    static func date(fromFileName fileName: String) -> Date? {
        guard let m = fileNameDateRegex.firstMatch(
                  in: fileName, range: NSRange(fileName.startIndex..., in: fileName)
              ), let y = Int((fileName as NSString).substring(with: m.range(at: 1))),
              let mo = Int((fileName as NSString).substring(with: m.range(at: 2))),
              let d = Int((fileName as NSString).substring(with: m.range(at: 3)))
        else { return nil }
        var comps = DateComponents()
        comps.year = y; comps.month = mo; comps.day = d; comps.hour = 12
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        return cal.date(from: comps)
    }

    private static let fileNameDateRegex = try! NSRegularExpression(pattern: #"(\d{4})-(\d{2})-(\d{2})"#)
}
