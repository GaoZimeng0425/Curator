package dev.curator.reader.ui.common

// 画一张 SVG 要花多少，按 AndroidSVG 1.4 的画法算（SVGAndroidRenderer 的 pushLayer、popLayer）。
// 算不准的地方一律往多了算。

/** [layers]：最多同时开着几张图层。半透明和蒙版要先画到另一张和画布一样大的位图上，一层套一层就一起占着内存 */
internal data class SvgCost(val layers: Int)

/** 套得比它深就不画：正常的几十层，画的时候每层都要递归 */
private const val MAX_DEPTH = 200

/** 要画的元素比它多就不画。引用几次算几次：几行 <use> 层层翻倍，能变成几十亿个 */
private const val MAX_WEIGHT = 200_000

/** 用蒙版的元素画完以后，还要再同时开两张图层来画蒙版，里外各画一遍 */
private const val MASK_LAYERS = 2
private const val MASK_PASSES = 2

/** 套得太深、绕回自己、画不完的返回 null。[text] 是 [tags] 所在的全文 */
internal fun costOf(text: String, tags: List<SvgTag>): SvgCost? {
    val rules = SvgRules(text, tags)
    val byId = HashMap<String, SvgNode>()
    val top = SvgNode(SvgLook.PLAIN)
    val open = arrayListOf(top)
    for (tag in tags) {
        if (tag.isClosing) {
            if (open.size > 1) open.removeAt(open.lastIndex)
            continue
        }
        val node = SvgNode(lookOf(tag, rules))
        tag.attributes["id"]?.let { byId.putIfAbsent(it, node) }
        open.last().children += node
        if (!tag.isEmpty) open += node
        if (open.size > MAX_DEPTH) return null
    }
    return if (measure(top, byId, 0)) SvgCost(top.layers) else null
}

private class SvgNode(val look: SvgLook) {
    val children = ArrayList<SvgNode>()
    var isEntered = false
    var isMeasured = false

    /** 画它一遍要走多少个元素 */
    var weight = 1

    /** 画它的时候最多同时开着几张图层 */
    var layers = 0
}

/** 算出 [node] 的两样花费；画不完的返回 false */
private fun measure(node: SvgNode, byId: Map<String, SvgNode>, depth: Int): Boolean {
    if (node.isMeasured) return true
    // 还没算完又走到这里，就是绕回自己了
    if (node.isEntered || depth > MAX_DEPTH) return false
    node.isEntered = true
    var inside = 0

    fun add(next: SvgNode, passes: Int, extraLayers: Int): Boolean {
        if (!measure(next, byId, depth + 1)) return false
        node.weight += next.weight * passes
        inside = maxOf(inside, next.layers + extraLayers)
        return node.weight <= MAX_WEIGHT
    }

    for (child in node.children) if (!add(child, 1, 0)) return false
    for (drawn in node.look.draws.mapNotNull(byId::get)) if (!add(drawn, 1, 0)) return false
    for (mask in node.look.masks.mapNotNull(byId::get)) if (!add(mask, MASK_PASSES, MASK_LAYERS)) return false
    node.layers = inside + if (node.look.needsLayer) 1 else 0
    node.isMeasured = true
    return true
}

// MARK: 样式

/** 样式里影响花费的几样。[draws] 是会再画一遍的 id（href、渐变、图案、剪切），[masks] 是蒙版的 id */
private class SvgLook(val isTranslucent: Boolean, val draws: List<String>, val masks: List<String>) {
    val needsLayer get() = isTranslucent || masks.isNotEmpty()

    operator fun plus(other: SvgLook) = when {
        other === PLAIN -> this
        this === PLAIN -> other
        else -> SvgLook(isTranslucent || other.isTranslucent, draws + other.draws, masks + other.masks)
    }

    companion object {
        val PLAIN = SvgLook(false, emptyList(), emptyList())
    }
}

/** 这些标签的 href 会把指着的元素再画一遍 */
private val DRAWS_HREF = setOf("use", "pattern", "tref", "textPath")

private val URL_REFERENCE = Regex("""url\(\s*['"]?#([^)'"]+)""")
private val NUMBER = Regex("""^\s*([+-]?[0-9.]+(?:[eE][+-]?[0-9]+)?)""")

private fun lookOf(tag: SvgTag, rules: SvgRules): SvgLook {
    val drawn = tag.href?.takeIf { tag.name in DRAWS_HREF && it.startsWith("#") }?.drop(1)
    val own = lookOf(tag.attributes.entries.map { it.key to it.value }) + lookOf(declarationsIn(tag.attributes["style"].orEmpty()))
    val all = own + rules.lookOf(tag)
    return if (drawn == null) all else all + SvgLook(false, listOf(drawn), emptyList())
}

private fun lookOf(properties: List<Pair<String, String>>): SvgLook {
    val isTranslucent = properties.any { (name, value) ->
        name == "opacity" && (NUMBER.find(value)?.groupValues?.get(1)?.toDoubleOrNull() ?: 1.0) < 1
    }
    val (masks, draws) = properties.filter { it.first != "style" && "url(" in it.second }.partition { it.first == "mask" }
    if (!isTranslucent && masks.isEmpty() && draws.isEmpty()) return SvgLook.PLAIN
    return SvgLook(isTranslucent, draws.flatMap(::referencesIn), masks.flatMap(::referencesIn))
}

private fun referencesIn(property: Pair<String, String>): List<String> =
    URL_REFERENCE.findAll(property.second).map { it.groupValues[1].trim() }.toList()

/** "opacity: .5; mask: url(#a)" 切成一条条 */
private fun declarationsIn(css: String): List<Pair<String, String>> =
    css.split(';').filter { ':' in it }.map { it.substringBefore(':').trim().lowercase() to it.substringAfter(':') }

// MARK: <style>

private val NOT_IN_SUBJECT = Regex("""\[[^\]]*]|:[\w:-]+(?:\([^)]*\))?""")
private val COMBINATOR = Regex("""[\s>+~]+""")
private val SIMPLE_SELECTOR = Regex("""[.#]?[^\s.#*]+""")

/**
 * <style> 里影响花费的规则。只看选择器最后那一截（.a g.b > #c 只看 #c），
 * 祖先、伪类、属性条件都当满足：宁可多算。
 */
private class SvgRules(text: String, tags: List<SvgTag>) {
    /** 最后一截拆成的几个条件（标签名、.类、#id），要同时满足 */
    private class Rule(val conditions: List<String>, val look: SvgLook)

    /** 按第一个条件找，免得每个元素把所有规则都试一遍；没有条件的（*）放在空串下 */
    private val rules: Map<String, List<Rule>> = tags.asSequence()
        .withIndex()
        .filter { (_, tag) -> tag.name == "style" && !tag.isClosing && !tag.isEmpty }
        .flatMap { (i, tag) -> rulesIn(text.substring(tag.end + 1, tags.getOrNull(i + 1)?.start ?: text.length)) }
        .groupBy { it.conditions.firstOrNull().orEmpty() }

    fun lookOf(tag: SvgTag): SvgLook {
        if (rules.isEmpty()) return SvgLook.PLAIN
        val classes = tag.attributes["class"].orEmpty().split(' ', '\t', '\n', '\r').filter { it.isNotEmpty() }.map { ".$it" }
        val traits = classes.toSet() + tag.name + tag.name.lowercase() + "#${tag.attributes["id"].orEmpty()}" + ""
        return traits.flatMap { rules[it].orEmpty() }
            .filter { traits.containsAll(it.conditions) }
            .fold(SvgLook.PLAIN) { look, rule -> look + rule.look }
    }

    private fun rulesIn(style: String): List<Rule> = buildList {
        val css = withoutComments(style.replace("<![CDATA[", "").replace("]]>", ""))
        var at = 0
        while (true) {
            val open = css.indexOf('{', at).takeIf { it >= 0 } ?: break
            val selectors = css.substring(at, open).substringAfterLast(';').substringAfterLast('}').trim()
            at = open + 1
            // @media 这类里面还是一条条规则，接着往里走
            if (selectors.startsWith("@")) continue
            val close = css.indexOf('}', open).takeIf { it >= 0 } ?: css.length
            val look = lookOf(declarationsIn(css.substring(open + 1, close)))
            if (look !== SvgLook.PLAIN) selectors.split(',').forEach { add(Rule(conditionsOf(it), look)) }
            at = close
        }
    }

    private fun conditionsOf(selector: String): List<String> {
        val subject = NOT_IN_SUBJECT.replace(selector, "").trim().split(COMBINATOR).last()
        return SIMPLE_SELECTOR.findAll(subject).map { it.value }.toList()
    }
}

private fun withoutComments(css: String): String = buildString {
    var at = 0
    while (true) {
        val open = css.indexOf("/*", at).takeIf { it >= 0 } ?: break
        append(css, at, open).append(' ')
        at = (css.indexOf("*/", open + 2).takeIf { it >= 0 } ?: return@buildString) + 2
    }
    append(css, at, css.length)
}
