import SwiftUI

// MARK: - 正文轻量块级 Markdown 渲染（零依赖）

/// `AttributedString(markdown:)` 只有行内语义（加粗/链接/行内码），块级结构
/// （标题字号、列表圆点、代码块等宽、引用条）`Text` 不会视觉呈现——
/// 这里做一遍块级预扫描逐块套样式，行内样式仍交给 AttributedString；
/// 解析不出的行原样兜底，永不丢字。
struct MarkdownBodyView: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(MarkdownBlockParser.parse(markdown).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func view(for block: MarkdownBlockParser.Block) -> some View {
        switch block {
        case let .heading(level, text):
            Text(MarkdownBlockParser.inline(text))
                .font(level <= 1 ? .title3.bold() : (level == 2 ? .headline : .subheadline.bold()))
                .textSelection(.enabled)
        case let .paragraph(text):
            Text(MarkdownBlockParser.inline(text))
                .font(.callout)
                .textSelection(.enabled)
        case let .bullet(items):
            // 缩进折成 padding：每 2 空格一层，嵌套列表视觉上退一层
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text(MarkdownBlockParser.inline(item.text))
                        .font(.callout)
                        .textSelection(.enabled)
                }
                .padding(.leading, CGFloat(item.indent) * 14)
            }
        case let .ordered(items):
            ForEach(Array(items.enumerated()), id: \.offset) { index, text in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(index + 1).")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Text(MarkdownBlockParser.inline(text))
                        .font(.callout)
                        .textSelection(.enabled)
                }
            }
        case let .code(_, lines):
            Text(lines.joined(separator: "\n"))
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.quinary.opacity(0.6), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        case let .quote(text):
            Text(MarkdownBlockParser.inline(text))
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .padding(.leading, 8)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(.tertiary)
                        .frame(width: 3)
                }
        case .divider:
            Divider()
        }
    }
}

// MARK: - 块级扫描器

/// 纯函数扫描：覆盖 README 高频块（标题/无序有序列表/围栏代码/引用/分隔线/段落），
/// 不追求 CommonMark 全集——解析不出的行按段落原样保留。口径可单测。
nonisolated enum MarkdownBlockParser {
    /// 无序项：text + 缩进层级（元组不能合成 Equatable，落成小结构体）。
    struct BulletItem: Equatable {
        let text: String
        let indent: Int
    }

    enum Block: Equatable {
        case heading(level: Int, text: String)
        case paragraph(String)
        case bullet(items: [BulletItem])
        case ordered(items: [String])
        case code(language: String?, lines: [String])
        case quote(String)
        case divider
    }

    /// 行内解析：粗体/链接/行内码交给 AttributedString（行内语义），失败原样兜底。
    static func inline(_ raw: String) -> AttributedString {
        (try? AttributedString(markdown: raw)) ?? AttributedString(raw)
    }

    static func parse(_ markdown: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []
        var bullets: [BulletItem] = []
        var ordered: [String] = []
        var quoteLines: [String] = []

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: "\n")))
            paragraph = []
        }

        func flushBullets() {
            guard !bullets.isEmpty else { return }
            blocks.append(.bullet(items: bullets))
            bullets = []
        }

        func flushOrdered() {
            guard !ordered.isEmpty else { return }
            blocks.append(.ordered(items: ordered))
            ordered = []
        }

        func flushQuote() {
            guard !quoteLines.isEmpty else { return }
            blocks.append(.quote(quoteLines.joined(separator: "\n")))
            quoteLines = []
        }

        func flushListsAndQuote() {
            flushBullets(); flushOrdered(); flushQuote()
        }

        func flushAll() {
            flushParagraph(); flushListsAndQuote()
        }

        var isFenced = false
        var fenceMarker = "```"
        var codeLanguage: String?
        var codeLines: [String] = []

        for rawLine in markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let indent = rawLine.prefix { $0 == " " }.count

            // 围栏代码：内部行原样收集（不再解释任何标记）
            if isFenced {
                if trimmed.hasPrefix(fenceMarker), trimmed.allSatisfy({ Array(fenceMarker).contains($0) }) {
                    blocks.append(.code(language: codeLanguage, lines: codeLines))
                    isFenced = false
                    codeLines = []
                    codeLanguage = nil
                } else {
                    codeLines.append(rawLine)
                }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flushAll()
                isFenced = true
                fenceMarker = String(trimmed.prefix(3))
                let language = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces)
                codeLanguage = language.isEmpty ? nil : language
                continue
            }

            if let heading = headingLevel(trimmed) {
                flushAll()
                blocks.append(.heading(level: heading.0, text: heading.1))
                continue
            }
            if isDivider(trimmed) {
                flushAll()
                blocks.append(.divider)
                continue
            }
            if trimmed.hasPrefix(">") {
                flushParagraph(); flushBullets(); flushOrdered()
                quoteLines.append(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces))
                continue
            }
            if let bullet = bulletItem(trimmed) {
                flushParagraph(); flushOrdered(); flushQuote()
                bullets.append(BulletItem(text: bullet, indent: indent / 2))
                continue
            }
            if let orderedItem = orderedItemText(trimmed) {
                flushParagraph(); flushBullets(); flushQuote()
                ordered.append(orderedItem)
                continue
            }
            if trimmed.isEmpty {
                flushAll()
                continue
            }
            flushListsAndQuote()
            paragraph.append(rawLine)
        }

        // 未闭合的围栏按代码块收尾；残余段落/列表照常落块
        if isFenced {
            blocks.append(.code(language: codeLanguage, lines: codeLines))
        }
        flushAll()
        return blocks
    }

    // MARK: 私有

    /// `#{1..6} 标题`；# 后必须跟空白，`#tag` 这类行内话题不算标题。
    private static func headingLevel(_ line: String) -> (Int, String)? {
        guard line.first == "#" else { return nil }
        let hashes = line.prefix { $0 == "#" }.count
        guard hashes <= 6 else { return nil }
        let rest = line.dropFirst(hashes)
        guard rest.first == " " || rest.first == "\t" else { return nil }
        let text = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : (hashes, text)
    }

    /// `- ` / `* ` / `+ ` 开头的无序项；`---`/`* * *` 已被分隔线先行截走。
    private static func bulletItem(_ line: String) -> String? {
        for marker in ["- ", "* ", "+ "] where line.hasPrefix(marker) {
            let text = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : text
        }
        return nil
    }

    /// `1. ` / `2) ` 形态的有序项。
    private static func orderedItemText(_ line: String) -> String? {
        let digits = line.prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9 else { return nil }
        let after = line.dropFirst(digits.count)
        guard after.first == "." || after.first == ")" else { return nil }
        let rest = after.dropFirst()
        guard rest.first == " " || rest.first == "\t" else { return nil }
        let text = rest.dropFirst().trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    /// 三个及以上同类 `-`/`*`/`_`（允许空格间隔）= 分隔线；须在无序项判定前检查。
    private static func isDivider(_ line: String) -> Bool {
        let compact = line.filter { !$0.isWhitespace }
        guard compact.count >= 3, let first = compact.first, ["-", "*", "_"].contains(first) else { return false }
        return compact.allSatisfy { $0 == first }
    }
}
