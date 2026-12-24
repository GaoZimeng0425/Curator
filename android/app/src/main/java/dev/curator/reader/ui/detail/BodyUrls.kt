package dev.curator.reader.ui.detail

import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull

// 正文地址补全，口径同 Mac 端 MarkdownHTML.swift（baseURL / anchoringRootRelativePaths / browsableURL）
// 与 GitHubRepoDetection：GitHub 仓库条目的资源走 raw.githubusercontent.com 的 HEAD（默认分支），
// 其他 http(s) 条目以原页面为基准。

/** 一个图片地址能不能当图用 */
internal sealed interface ImageAddress {
    /** [forDark]：GitHub 的 #gh-dark-mode-only 是 true，#gh-light-mode-only 是 false，没写是 null */
    data class Usable(val url: String, val forDark: Boolean?) : ImageAddress

    /** 徽章和头像：不显示 */
    data object Hidden : ImageAddress

    /** 补不出来、不是 http(s)、或 .svgz：换成 alt */
    data object Unusable : ImageAddress
}

private data class GitHubRepo(val owner: String, val name: String) {
    val rawBase: HttpUrl = "https://raw.githubusercontent.com/$owner/$name/HEAD/".toHttpUrl()
    val page: HttpUrl = "https://github.com/$owner/$name/".toHttpUrl()
}

internal class BodyUrls(itemUrl: String?) {
    private val page: HttpUrl? = itemUrl?.trim()?.toHttpUrlOrNull()
    private val repo: GitHubRepo? = page?.let(::gitHubRepoOf)

    /** 图片地址：补全 → github.com 的文件页换成 raw → 剔掉徽章、头像和 .svgz */
    fun image(address: String): ImageAddress {
        val resolved = resolve(address.trim()) ?: return ImageAddress.Unusable
        val url = rawFileUrl(resolved.inRepoPage ?: resolved.url) ?: resolved.url
        val forDark = when (resolved.url.fragment) {
            "gh-dark-mode-only" -> true
            "gh-light-mode-only" -> false
            else -> null
        }
        return when {
            isBadge(url) || isAvatar(url) -> ImageAddress.Hidden
            // 深色那张 .svgz 不用再给一遍 alt，浅色那张会给
            isZippedSvg(url) -> if (forDark == true) ImageAddress.Hidden else ImageAddress.Unusable
            forDark != null -> ImageAddress.Usable(url.newBuilder().fragment(null).build().toString(), forDark)
            else -> ImageAddress.Usable(url.toString(), null)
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

// MARK: 徽章、头像与 .svgz

/**
 * 徽章接口的地址开头。只写到接口这一层：circleci.com 这类站点自己也有博客和真图片。
 * 不求列全：图条加载回来还会按实际大小和格式再筛一次。
 */
private val BADGE_ENDPOINTS = listOf(
    "img.shields.io/", "badgen.net/", "flat.badgen.net/", "img.badgesize.io/", "badgesize.io/", "poser.pugx.org/",
    "david-dm.org/", "komarev.com/ghpvc/", "circleci.com/gh/", "ci.appveyor.com/api/projects/status/",
    "coveralls.io/repos/", "scrutinizer-ci.com/g/", "saucelabs.com/buildstatus/", "saucelabs.com/browser-matrix/",
    "app.saucelabs.com/buildstatus/", "app.saucelabs.com/browser-matrix/", "app.fossa.com/api/projects/",
    "app.fossa.io/api/projects/", "hosted.weblate.org/widget/", "hosted.weblate.org/widgets/",
)

/** 光看开头分不出来的徽章接口 */
private val BADGE_PATTERNS = listOf(
    Regex("""^godoc\.org/.+\?status\.(svg|png)"""),
    Regex("""^quay\.io/repository/.+/status(\?|$)"""),
    Regex("""^codecov\.io/.+/coverage\.svg"""),
    // Azure Pipelines：dev.azure.com/<组织>/… 或 <组织>.visualstudio.com/…
    Regex("""^(dev\.azure|[^./]+\.visualstudio)\.com/.+/_apis/build/status"""),
    // Travis：/<用户>/<项目>.svg
    Regex("""^((www|api|app|secure)\.)?travis-ci\.(org|com)/[^/]+/[^/]+\.(svg|png)(\?|$)"""),
)

private val RASTER_EXTENSIONS = listOf(".png", ".jpg", ".jpeg", ".gif", ".webp", ".avif", ".bmp", ".heic", ".ico")

private fun isBadge(url: HttpUrl): Boolean {
    val address = url.host + url.encodedPath + url.encodedQuery?.let { "?$it" }.orEmpty()
    if (BADGE_ENDPOINTS.any(address::startsWith) || BADGE_PATTERNS.any { it.containsMatchIn(address) }) return true
    // badge.fury.io、badges.gitter.im：整台主机只发徽章，.png 也是
    if (isNamedBadge(url.host)) return true
    // …/badge.svg、/badge/<项目>、/status-badge/…、/project_badges/…；真图片文件除外，可能是仓库里 badges/ 目录下的图
    return RASTER_EXTENSIONS.none(url.pathSegments.last().lowercase()::endsWith) && url.pathSegments.any(::isNamedBadge)
}

private fun isNamedBadge(name: String): Boolean =
    name.lowercase().split('-', '_', '.').any { it == "badge" || it == "badges" }

/**
 * 头像的地址，不管多大都不当图：赞助者、贡献者动辄上百个，会把正经的图挤没。
 * 一行一种写法；最后两行是把一群头像拼成一张的「头像墙」。
 */
private val AVATAR_PATTERNS = listOf(
    Regex("""^avatars[^./]*\.githubusercontent\.com/"""),
    // github.com/<用户名>.png
    Regex("""^(www\.)?github\.com/[^/]+\.png$"""),
    Regex("""^([^/]+\.)?gravatar\.com/avatar/"""),
    // …/sponsor/0/avatar.svg、…/tiers/gold/0/avatar
    Regex("""^(www\.)?opencollective\.com/.+/avatar(\.[a-z]+)?$"""),
    // /<项目>/<哈希>/logo/256.png、/<用户>/avatar.png
    Regex("""^images\.opencollective\.com/.+/(avatar|logo)([/.]|$)"""),
    Regex("""^contrib\.rocks/image$|^(www\.)?opencollective\.com/[^/]+/(tiers/[^/]+|contributors|backers|sponsors)\.(svg|png|jpg)$"""),
    Regex("""^(www\.)?openomy\.app/svg$"""),
)

private fun isAvatar(url: HttpUrl): Boolean {
    val address = url.host + url.encodedPath.lowercase()
    return AVATAR_PATTERNS.any { it.containsMatchIn(address) }
}

private fun isZippedSvg(url: HttpUrl): Boolean = url.pathSegments.last().lowercase().endsWith(".svgz")

/** 是不是图片文件名（用来判断 alt 有没有意义） */
internal fun hasImageExtension(name: String): Boolean {
    val lower = name.lowercase()
    return lower.endsWith(".svg") || RASTER_EXTENSIONS.any(lower::endsWith)
}

private val SCHEME = Regex("^([a-zA-Z][a-zA-Z0-9+.-]*):")

/** 小写的协议名；相对地址返回 null */
private fun schemeOf(address: String): String? = SCHEME.find(address)?.groupValues?.get(1)?.lowercase()
