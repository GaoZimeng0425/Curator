import Foundation

/// 三条收集管线对应的三个来源。
enum Source: String, Codable, CaseIterable, Identifiable, Hashable {
    case macOS
    case android = "Android"
    case productHunt = "Product Hunt"

    var id: String {
        rawValue
    }

    var badge: String {
        switch self {
        case .macOS: "MAC"
        case .android: "AND"
        case .productHunt: "PH"
        }
    }

    var handbookDirectoryName: String {
        switch self {
        case .macOS: "handbook"
        case .android: "android-handbook"
        case .productHunt: "producthunt-handbook"
        }
    }
}
