package dev.curator.reader.ui.detail

import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

// 正文地址补全，口径同 Mac 端 MarkdownHTML.swift（baseURL / anchoringRootRelativePaths / browsableURL）
// 与 GitHubRepoDetection：GitHub 仓库条目的资源走 raw.githubusercontent.com 的 HEAD（默认分支），
// 其他 http(s) 条目以原页面为基准。

/** 一个图片地址能不能当图用 */
internal sealed interface ImageAddress {
    data class Usable(val url: String) : ImageAddress

    /** 徽章：不算图，只剩徽章的一行整行去掉 */
    data object Badge : ImageAddress

    /** 补不出来、不是 http(s)、或 .svg：不算图，原文留着 */
    data object Unusable : ImageAddress
}

private data class GitHubRepo(val owner: String, val name: String) {
    val rawBase: HttpUrl = "https://raw.githubusercontent.com/$owner/$name/HEAD/".toHttpUrl()
    val page: HttpUrl = "https://github.com/$owner/$name/".toHttpUrl()
}

internal class BodyUrls(itemUrl: String?) {
    private val page: HttpUrl? = itemUrl?.trim()?.toHttpUrlOrNull()
    private val repo: GitHubRepo? = page?.let(::gitHubRepoOf)

    /** 图片地址：补全 → github.com 的文件页换成 raw → 剔掉徽章和 .svg */
    fun image(address: String): ImageAddress {
        val resolved = resolve(address.trim()) ?: return ImageAddress.Unusable
        val url = rawFileUrl(resolved.inRepoPage ?: resolved.url) ?: resolved.url
        return when {
            isBadge(url) -> ImageAddress.Badge
            isSvg(url) -> ImageAddress.Unusable
            else -> ImageAddress.Usable(url.toString())
        }
    }

    /** 点出去的链接：补全后落在 raw 基准下的换成 github.com 的 blob 页；页内锚点等去不了的返回 null */
    fun link(address: String): String? {
        val text = address.trim()
        val scheme = schemeOf(text)
        if (scheme == "mailto") return text
        val resolved = resolve(text) ?: return null
        resolved.inRepoPage?.let { return it.toString() }
        val url = resolved.url.toString()
        val rawBase = repo?.rawBase?.toString()
        return when {
            repo != null && rawBase != null && url.startsWith(rawBase) ->
                "${repo.page}blob/HEAD/${url.removePrefix(rawBase)}"
            // 写死的外链原样给出，不改写用户看到的形状
            scheme != null -> text
            else -> url
        }
    }

    /** [inRepoPage]：../../ 越过仓库根的写法，在 GitHub 上落到仓库页（../../releases、../../raw/main/a.png） */
    private class Resolved(val url: HttpUrl, val inRepoPage: HttpUrl? = null)

    private fun resolve(address: String): Resolved? {
        if (address.isEmpty() || address.startsWith("#")) return null
        val scheme = schemeOf(address)
        return when {
            scheme == "http" || scheme == "https" -> address.toHttpUrlOrNull()?.let { Resolved(it) }
            scheme != null -> null
            address.startsWith("//") || repo == null -> page?.resolve(address)?.let { Resolved(it) }
            else -> resolveInRepo(address, repo)
        }
    }

    /**
     * 仓库内的相对地址：/ 开头从仓库根算，../ 最多退到仓库根
     * （README 放在 .github/ 或 docs/ 下时会这么写，正文里看不出它在哪一层）。
     */
    private fun resolveInRepo(address: String, repo: GitHubRepo): Resolved? {
        val pathEnd = address.indexOfFirst { it == '?' || it == '#' }.let { if (it < 0) address.length else it }
        val segments = ArrayList<String>()
        var climbs = 0
        for (segment in address.substring(0, pathEnd).replace('\\', '/').split('/')) {
            when (segment) {
                "", "." -> Unit
                ".." -> if (segments.isEmpty()) climbs++ else segments.removeAt(segments.lastIndex)
                else -> segments += segment
            }
        }
        // 开头补 ./：文件名里带冒号时不会被当成协议
        val relative = "./" + segments.joinToString("/") + address.substring(pathEnd)
        val url = repo.rawBase.resolve(relative) ?: return null
        return Resolved(url, inRepoPage = if (climbs >= 2) repo.page.resolve(relative) else null)
    }
}

// MARK: GitHub

/** github.com/features/actions 这类导航路径的首段（同 Mac 端 GitHubRepoDetection.nonRepoFirstSegments） */
private val NON_REPO_FIRST_SEGMENTS = setOf(
    "about", "apps", "business", "codespaces", "collections", "enterprise", "events",
    "explore", "features", "gist", "issues", "login", "marketplace", "new", "nonprofit",
    "notifications", "open-source", "orgs", "pricing", "pulls", "readme", "security",
    "settings", "sponsors", "signup", "site", "sso", "topics", "watch",
)

private fun isGitHubPage(url: HttpUrl): Boolean = url.host == "github.com" || url.host == "www.github.com"

private fun gitHubRepoOf(url: HttpUrl): GitHubRepo? {
    if (!isGitHubPage(url)) return null
    val segments = url.encodedPathSegments.filter { it.isNotEmpty() }
    if (segments.size < 2) return null
    val owner = segments[0].lowercase()
    val name = segments[1].removeSuffix(".git")
    if (owner in NON_REPO_FIRST_SEGMENTS || name.isEmpty()) return null
    return GitHubRepo(owner, name)
}

/** github.com/<o>/<r>/blob|raw/<分支>/<路径> 是网页或跳转，图要从 raw.githubusercontent.com 取 */
private fun rawFileUrl(url: HttpUrl): HttpUrl? {
    val segments = url.encodedPathSegments
    if (!isGitHubPage(url) || segments.size < 5 || (segments[2] != "blob" && segments[2] != "raw")) return null
    val path = (segments.take(2) + segments.drop(3)).joinToString("/")
    return "https://raw.githubusercontent.com/$path".toHttpUrlOrNull()
}

// MARK: 徽章与 .svg

/** README 里从这些站点引的图只会是徽章（含它们的子域名） */
private val BADGE_HOSTS = setOf(
    "shields.io", "badgen.net", "badge.fury.io", "badges.gitter.im", "badgesize.io", "badge.socket.dev",
    "codecov.io", "coveralls.io", "travis-ci.org", "travis-ci.com", "circleci.com", "ci.appveyor.com",
    "snyk.io", "codacy.com", "codeclimate.com", "sonarcloud.io", "goreportcard.com", "packagephobia.com",
    "bestpractices.dev", "bestpractices.coreinfrastructure.org", "securityscorecards.dev", "scorecard.dev",
    "david-dm.org", "isitmaintained.com", "pepy.tech", "trendshift.io", "komarev.com",
    "hits.seeyoufarm.com", "hits.dwyl.com", "visitor-badge.laobi.icu", "visitor-badge.glitch.me",
)

private val RASTER_EXTENSIONS = listOf(".png", ".jpg", ".jpeg", ".gif", ".webp", ".avif", ".bmp", ".heic", ".ico")

private fun isBadge(url: HttpUrl): Boolean {
    if (BADGE_HOSTS.any { url.host == it || url.host.endsWith(".$it") }) return true
    val segments = url.pathSegments.map { it.lowercase() }
    val file = segments.last()
    // GitHub Actions 的 …/badge.svg；其他站点的 /badge/<项目>（真图片文件除外：可能是仓库里 badges/ 目录下的图）
    return file == "badge.svg" ||
        (segments.any { it == "badge" || it == "badges" } && RASTER_EXTENSIONS.none(file::endsWith))
}

private fun isSvg(url: HttpUrl): Boolean {
    val file = url.pathSegments.last().lowercase()
    return file.endsWith(".svg") || file.endsWith(".svgz") || file == "svg"
}

/** 是不是图片文件名（用来判断 alt 有没有意义） */
internal fun hasImageExtension(name: String): Boolean {
    val lower = name.lowercase()
    return lower.endsWith(".svg") || RASTER_EXTENSIONS.any(lower::endsWith)
}

/** 小写的协议名；相对地址返回 null */
internal fun schemeOf(address: String): String? {
    val colon = address.indexOfFirst { !it.isAsciiLetter() && !it.isAsciiDigit() && it !in "+-." }
    if (colon <= 0 || address[colon] != ':' || !address[0].isAsciiLetter()) return null
    return address.substring(0, colon).lowercase()
}
