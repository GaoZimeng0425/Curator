import SwiftUI

// MARK: - Design 增补：文章形骨架（Views/SkeletonViews 的 ArticleSkeletonView，requirements §5.7「loading」）

extension Design.Metrics {
    /// 段数、每段满行的行数
    nonisolated static let skeletonParagraphCount = 3
    nonisolated static let skeletonParagraphLineCount = 3
    /// 每段末行右边空出多少
    nonisolated static let skeletonLastLineInset: CGFloat = 200
}
