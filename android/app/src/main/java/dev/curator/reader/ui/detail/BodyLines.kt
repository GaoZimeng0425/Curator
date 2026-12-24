package dev.curator.reader.ui.detail

// 行的视图：块结构按行扫，每进一层引用或列表就去掉一层前缀，但始终记得自己在原文的哪里。

/** 原文里的一行；[end] 不含换行符，[next] 是下一行开头 */
internal class SourceLine(val start: Int, val end: Int, val next: Int)

/**
 * 一行里去掉外层容器前缀（引用的 >、列表的缩进）之后剩下的部分。
 * [column] 是 [pos] 所在的显示列（算制表符用），[pad] 是被吃掉一半的制表符剩下的列数。
 */
internal class LineView(
    private val src: String,
    val line: SourceLine,
    private val pos: Int,
    private val column: Int,
    private val pad: Int,
    /** 前缀里有列表符号：这一行去空了也不能整行删，否则列表项就没了 */
    val hasListMarker: Boolean,
) {
    val indent: Int
    val textStart: Int

    init {
        var c = column
        var p = pos
        while (p < line.end && (src[p] == ' ' || src[p] == '\t')) {
            c += widthAt(p, c)
            p++
        }
        indent = pad + c - column
        textStart = p
    }

    val isBlank get() = textStart == line.end
    val first: Char get() = src[textStart]

    private fun widthAt(p: Int, c: Int): Int = if (src[p] == '\t') 4 - c % 4 else 1

    /** 吃掉开头至多 [count] 列空白 */
    fun dropColumns(count: Int): LineView {
        if (count <= pad) return LineView(src, line, pos, column, pad - count, hasListMarker)
        var left = count - pad
        var c = column
        var p = pos
        while (left > 0 && p < line.end && (src[p] == ' ' || src[p] == '\t')) {
            val width = widthAt(p, c)
            c += width
            p++
            if (width > left) return LineView(src, line, p, c, width - left, hasListMarker)
            left -= width
        }
        return LineView(src, line, p, c, 0, hasListMarker)
    }

    /** 跳过从 [textStart] 起的 [length] 个标记字符 */
    fun afterMarker(length: Int, isListMarker: Boolean = false): LineView =
        LineView(src, line, textStart + length, column + indent - pad + length, 0, hasListMarker || isListMarker)
}

/** 叶子的文字（各行去掉前缀后接起来）以及它和原文位置的对应 */
internal class LeafText(val text: String, private val starts: IntArray, private val sourceStarts: IntArray, val views: List<LineView>) {
    val lineCount get() = starts.size

    fun lineStart(line: Int): Int = starts[line]

    /** 行尾，不含换行 */
    fun lineEnd(line: Int): Int = if (line + 1 < starts.size) starts[line + 1] - 1 else text.length

    fun lineOf(pos: Int): Int {
        val found = starts.binarySearch(pos)
        return if (found >= 0) found else -found - 2
    }

    fun sourceOf(pos: Int): Int {
        val line = lineOf(pos)
        return sourceStarts[line] + pos - starts[line]
    }

    /** 区间右端点：落在行首时要算到上一行的末尾，不能把下一行的前缀也圈进来 */
    fun sourceEndOf(pos: Int): Int = if (pos == 0) sourceOf(0) else sourceOf(pos - 1) + 1

    companion object {
        fun of(src: String, views: List<LineView>): LeafText {
            val text = StringBuilder()
            val starts = IntArray(views.size)
            views.forEachIndexed { index, view ->
                if (index > 0) text.append('\n')
                starts[index] = text.length
                text.append(src, view.textStart, view.line.end)
            }
            return LeafText(text.toString(), starts, IntArray(views.size) { views[it].textStart }, views)
        }

        fun ofCell(src: String, view: LineView, start: Int, end: Int): LeafText =
            LeafText(src.substring(start, end), intArrayOf(0), intArrayOf(start), listOf(view))
    }
}
