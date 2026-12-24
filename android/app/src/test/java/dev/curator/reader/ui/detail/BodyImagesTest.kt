package dev.curator.reader.ui.detail

import dev.curator.reader.ui.common.ShownSize
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

private const val REPO = "https://github.com/Owner/Repo"
private const val RAW = "https://raw.githubusercontent.com/owner/Repo/HEAD"

/** 正文切图：哪些算图，地址、图注、链接各是什么（文字怎么留见 BodyTextTest） */
class BodyImagesTest {

    private fun imagesOf(markdown: String, itemUrl: String? = REPO) = parseBody(markdown, itemUrl).images

    private fun urlsOf(markdown: String, itemUrl: String? = REPO) = imagesOf(markdown, itemUrl).map { it.url }

    private fun captionOf(markdown: String) = imagesOf(markdown).single().caption

    // MARK: 地址补全

    @Test
    fun `GitHub 条目：相对地址按仓库根补成 raw 地址`() {
        val body = "![](a.png)\n![](./docs/b.png)\n![](../img/c.png)\n![](/docs/d.png)\n![](docs/../e.png)"
        val expected = listOf("$RAW/a.png", "$RAW/docs/b.png", "$RAW/img/c.png", "$RAW/docs/d.png", "$RAW/e.png")
        assertEquals(expected, urlsOf(body))
        assertEquals("条目链接指向仓库里的深路径，仍从仓库根算", expected, urlsOf(body, "$REPO/tree/main/docs"))
    }

    @Test
    fun `HTML 写的图同样补全，地址里的实体解开`() {
        assertEquals(
            listOf("$RAW/a.png", "$RAW/b.png?v=1&w=2"),
            urlsOf("<img src=\"./a.png\">\n\n<img src=\"/b.png?v=1&amp;w=2\">"),
        )
    }

    @Test
    fun `越过仓库根的写法落到 GitHub 仓库页`() {
        val image = imagesOf("[![](../../raw/main/a.png)](../../releases)").single()
        assertEquals("https://raw.githubusercontent.com/owner/Repo/main/a.png", image.url)
        assertEquals("https://github.com/owner/Repo/releases", image.link)
    }

    @Test
    fun `其他条目：相对地址按原页面补全`() {
        assertEquals(
            listOf("https://example.com/blog/a.png", "https://example.com/b.png", "https://example.com/c.png", "https://cdn.example.com/d.png"),
            urlsOf("![](a.png)\n![](../b.png)\n![](/c.png)\n![](//cdn.example.com/d.png)", "https://example.com/blog/post.html"),
        )
        assertEquals(
            "github.com 的功能页不是仓库",
            listOf("https://github.com/features/a.png"),
            urlsOf("![](a.png)", "https://github.com/features/actions"),
        )
    }

    @Test
    fun `没有条目链接：相对地址不算图，留下 alt`() {
        val body = "![甲](a.png)\n\n![乙](https://example.com/b.png)"
        assertEquals(listOf("https://example.com/b.png"), urlsOf(body, null))
        assertEquals("补不全的留下 alt", listOf("甲", "图0"), outlineOf(body, null))
        assertEquals("条目链接不是网页也一样", emptyList<String>(), urlsOf("![甲](a.png)", "dia://settings"))
    }

    @Test
    fun `github 的 blob 和 raw 页换成 raw 地址`() {
        assertEquals(
            listOf("https://raw.githubusercontent.com/o/r/main/i/a.png", "https://raw.githubusercontent.com/o/r/v1/b.png"),
            urlsOf("![](https://github.com/o/r/blob/main/i/a.png?raw=true) ![](https://github.com/o/r/raw/v1/b.png)", null),
        )
    }

    // MARK: HTML 写法

    @Test
    fun `HTML 各种写法都认得出图`() {
        val spellings = listOf(
            "<p align=\"center\"><img src=\"a.png\" alt=\"甲\"></p>",
            "<p align=center>\n  <img\n    alt='甲'\n    src='a.png'\n  />\n</p>",
            "<IMG SRC=a.png ALT=甲>",
            "<img src=a.png alt=甲/>",
            "文字里的 <img alt=\"甲\" src=\"a.png\"> 一样",
        )
        for (html in spellings) {
            assertEquals(html, listOf(BodyImage("$RAW/a.png", caption = "甲")), imagesOf(html))
        }
    }

    @Test
    fun `picture 分别取到浅色和深色地址`() {
        val image = imagesOf(
            """
            <picture>
              <source media="(prefers-color-scheme: dark)" srcset="dark.png">
              <source media="(prefers-color-scheme: light)" srcset="light.png 1x, light@2x.png 2x">
              <img alt="标志" src="fallback.png">
            </picture>
            """.trimIndent(),
        ).single()
        assertEquals(BodyImage("$RAW/light.png", darkUrl = "$RAW/dark.png", caption = "标志"), image)
    }

    @Test
    fun `picture 没分深浅色时用 img 的地址`() {
        val image = imagesOf("<picture><source type=\"image/webp\" srcset=\"a.webp\"><img src=\"a.png\"></picture>").single()
        assertEquals("$RAW/a.png", image.url)
        assertNull(image.darkUrl)
    }

    @Test
    fun `GitHub 按深浅分开写的相邻两张合成一张`() {
        val merged = BodyImage("$RAW/l.png", darkUrl = "$RAW/d.png", caption = "标志")
        for (body in listOf(
            "![标志](l.png#gh-light-mode-only)\n![标志](d.png#gh-dark-mode-only)",
            "![标志](d.png#gh-dark-mode-only)\n\n![标志](l.png#gh-light-mode-only)",
            "<p>\n<img alt=\"标志\" src=\"d.png#gh-dark-mode-only\">\n<img alt=\"标志\" src=\"l.png#gh-light-mode-only\">\n</p>",
        )) {
            assertEquals(body, listOf(merged), imagesOf(body))
            assertEquals(body, listOf("图0"), outlineOf(body, REPO))
        }
        val apart = "![](d.png#gh-dark-mode-only)\n\n隔着字\n\n![](l.png#gh-light-mode-only)"
        assertEquals("不相邻的不合", listOf("$RAW/d.png", "$RAW/l.png"), urlsOf(apart))
        assertEquals(".svgz 的两张只留一份 alt", listOf("标志"), outlineOf("![标志](l.svgz#gh-light-mode-only) ![标志](d.svgz#gh-dark-mode-only)", REPO))
    }

    /** 评审发现的回归：合并时直接覆盖，后一次的图注盖掉了前一次的 */
    @Test
    fun `同一对深浅图出现两次：图注以首次的为准`() {
        val body = "![甲](l.png#gh-light-mode-only)![甲](d.png#gh-dark-mode-only)\n\n文\n\n" +
            "![乙](l.png#gh-light-mode-only)![乙](d.png#gh-dark-mode-only)"
        assertEquals(listOf(BodyImage("$RAW/l.png", darkUrl = "$RAW/d.png", caption = "甲")), imagesOf(body))
        assertEquals(listOf("图0", "文", "图0"), outlineOf(body, REPO))
    }

    /** 评审发现的回归：同一个浅色地址在列表里占了两条 */
    @Test
    fun `浅色图先单独用过，再以深色在前成对出现：仍只有一条`() {
        val body = "![甲](l.png)\n\n文\n\n![乙](d.png#gh-dark-mode-only)![乙](l.png#gh-light-mode-only)"
        assertEquals(listOf(BodyImage("$RAW/l.png", darkUrl = "$RAW/d.png", caption = "甲")), imagesOf(body))
        assertEquals(listOf("图0", "文", "图0"), outlineOf(body, REPO))
    }

    // MARK: 不算图的

    @Test
    fun `徽章、图标、svgz、data 地址不算图`() {
        val rejected = listOf(
            "![b](https://img.shields.io/npm/v/x)",
            "![b](https://badgen.net/npm/v/x)",
            "![b](https://badge.fury.io/js/x.png)",
            "![b](https://github.com/o/r/actions/workflows/ci.yml/badge.svg)",
            "<img src=\"icon.png\" width=\"20\">",
            "<img src=\"icon.png\" width=\"300\" height=\"47px\">",
            "<img src=\"icon.png\" style=\"width: 16px\">",
            "![s](logo.svgz)",
            "![s](logo.svgz?raw=true)",
            "![d](data:image/png;base64,AAAA)",
            "![f](file:///a.png)",
        )
        for (markdown in rejected) {
            assertEquals(markdown, listOf("$RAW/real.png"), urlsOf("$markdown 文字\n\n![](real.png)"))
        }
    }

    /** 评审发现的回归：按整个站点判断时，这些站点自己博客里的图也被当成徽章删掉 */
    @Test
    fun `有徽章接口的站点，自己的图照常算图`() {
        val cover = "https://circleci.com/blog/media/posts/q4-pulse/cover.webp"
        assertEquals(
            listOf("前文", "图0", "后文"),
            outlineOf("前文\n\n![封面](/blog/media/posts/q4-pulse/cover.webp)\n\n后文", "https://circleci.com/blog/q4-pulse/"),
        )
        for (url in listOf(cover, "https://blog.codacy.com/hs-fs/hubfs/hero-3.png?width=1740&height=450", "https://snyk.io/a/hero.png", "$RAW/docs/badges/shot.png")) {
            assertEquals(listOf(url), urlsOf("![]($url)"))
        }
        val badges = listOf(
            "https://circleci.com/gh/o/r.svg?style=shield", "https://dl.circleci.com/status-badge/img/gh/o/r/tree/main.svg",
            "https://app.codacy.com/project/badge/Grade/abc", "https://snyk.io/test/github/o/r/badge.svg",
            "https://codecov.io/gh/o/r/branch/main/graph/badge.svg", "https://travis-ci.org/o/r.svg?branch=main",
        )
        for (url in badges) assertEquals(url, emptyList<String>(), outlineOf("![徽章]($url)", REPO))
    }

    /** 评审发现的回归：这些接口的地址里没有 badge 字样，或者返回的是 .png，曾经进了图片列表 */
    private fun assertBadges(vararg urls: String) {
        for (url in urls) assertEquals(url, listOf("文"), outlineOf("![徽章]($url)\n\n文", REPO))
    }

    @Test
    fun `徽章接口：badgesize`() = assertBadges(
        "https://img.badgesize.io/o/r/main/dist/a.min.js?compression=gzip&label=gzip%20size", "https://badgesize.io/https://unpkg.com/a/a.js",
    )

    @Test
    fun `徽章接口：godoc 看 status 参数`() {
        assertBadges("https://godoc.org/github.com/o/r?status.svg", "https://godoc.org/github.com/o/r?status.png")
        assertEquals("没有这个参数的不算", listOf("https://godoc.org/a/hero.png"), urlsOf("![](https://godoc.org/a/hero.png)"))
    }

    @Test
    fun `徽章接口：poser`() = assertBadges("https://poser.pugx.org/o/r/v/stable", "https://poser.pugx.org/o/r/downloads.png")

    @Test
    fun `徽章接口：Azure Pipelines`() = assertBadges(
        "https://dev.azure.com/o/p/_apis/build/status/r%20CI?branchName=main", "https://o.visualstudio.com/p/_apis/build/status/12",
    )

    @Test
    fun `徽章接口：scrutinizer`() = assertBadges("https://scrutinizer-ci.com/g/o/r/badges/quality-score.png?b=master")

    @Test
    fun `徽章接口：quay`() = assertBadges("https://quay.io/repository/o/r/status", "https://quay.io/repository/o/r/status?token=x")

    @Test
    fun `徽章接口：saucelabs`() = assertBadges("https://saucelabs.com/buildstatus/o", "https://app.saucelabs.com/browser-matrix/o.svg")

    @Test
    fun `徽章接口：coveralls 的 png`() = assertBadges(
        "https://coveralls.io/repos/o/r/badge.png?branch=master", "https://coveralls.io/repos/github/o/r/badge.svg",
    )

    @Test
    fun `徽章接口：travis 的 png`() {
        assertBadges("https://travis-ci.org/o/r.png?branch=master", "https://secure.travis-ci.org/o/r.png", "https://api.travis-ci.com/o/r.svg")
        val photo = "https://www.travis-ci.com/wp-content/uploads/2026/hero.png"
        assertEquals("它自己网站上的图照常算", listOf(photo), urlsOf("![]($photo)"))
    }

    @Test
    fun `徽章接口：codecov 的 coverage、fossa、weblate`() = assertBadges(
        "https://codecov.io/github/o/r/coverage.svg?branch=main",
        "https://app.fossa.com/api/projects/git%2Bgithub.com%2Fo%2Fr.svg?type=shield",
        "https://hosted.weblate.org/widget/p/c/multi-auto.svg", "https://hosted.weblate.org/widgets/p/-/287x66-grey.png",
    )

    @Test
    fun `写明 64 以上或写百分比的仍算图，60 的不算`() {
        assertEquals(
            listOf("$RAW/a.png", "$RAW/b.png"),
            urlsOf("<img src=\"a.png\" width=\"64\">\n\n<img src=\"b.png\" width=\"30%\">"),
        )
        assertEquals(
            listOf("$RAW/c.png"),
            urlsOf("<img src=\"a.png\" width=\"60\">\n\n<img src=\"b.png\" width=\"300\" height=\"60px\">\n\n<img src=\"c.png\" height=\"64\">"),
        )
    }

    // MARK: .svg

    @Test
    fun `svg 和别的图一样进图片列表，不再换成 alt`() {
        val spellings = mapOf(
            "![标志](logo.svg)" to "$RAW/logo.svg",
            "![标志](logo.svg?raw=true)" to "$RAW/logo.svg?raw=true",
            "![标志](https://example.com/a/logo.SVG)" to "https://example.com/a/logo.SVG",
            "<img src=\"docs/logo.svg\" alt=\"标志\">" to "$RAW/docs/logo.svg",
        )
        for ((markdown, url) in spellings) {
            assertEquals(markdown, listOf(BodyImage(url, caption = "标志")), imagesOf(markdown))
            assertEquals(markdown, listOf("图0"), outlineOf(markdown, REPO))
        }
    }

    @Test
    fun `深浅两张都是 svg：按主题各取各的`() {
        val merged = BodyImage("$RAW/l.svg", darkUrl = "$RAW/d.svg", caption = "标志")
        for (body in listOf(
            "![标志](l.svg#gh-light-mode-only) ![标志](d.svg#gh-dark-mode-only)",
            "<picture><source media=\"(prefers-color-scheme: dark)\" srcset=\"d.svg\"><img alt=\"标志\" src=\"l.svg\"></picture>",
        )) {
            assertEquals(body, listOf(merged), imagesOf(body))
        }
    }

    @Test
    fun `写明的显示大小跟着图走，同一张出现几次取大的`() {
        assertEquals(ShownSize(width = 200.0), imagesOf("<img src=\"a.svg\" width=\"200\">").single().shown)
        assertEquals(ShownSize(80.0, 90.0), imagesOf("<img src=\"a.svg\" height=\"90px\" style=\"width: 80px\">").single().shown)
        assertEquals("百分比不算写明", null, imagesOf("<img src=\"a.svg\" width=\"50%\">").single().shown)
        assertEquals(
            ShownSize(width = 200.0, height = 70.0),
            imagesOf("![](a.svg)\n\n<img src=\"a.svg\" width=\"200\">\n\n<img src=\"a.svg\" width=\"90\" height=\"70\">").single().shown,
        )
    }

    // MARK: 头像

    /** 写明 100 宽：靠地址认出来的，不是靠尺寸 */
    private fun assertAvatars(vararg urls: String) {
        for (url in urls) {
            assertEquals(url, listOf("文"), outlineOf("<a href=\"https://example.com\"><img src=\"$url\" width=\"100\" alt=\"某人\"></a>\n\n文", REPO))
        }
    }

    private fun assertPictures(vararg urls: String) = assertEquals(urls.toList(), urls.flatMap { urlsOf("![]($it)") })

    @Test
    fun `头像：GitHub`() {
        assertAvatars(
            "https://avatars.githubusercontent.com/u/1?v=4", "https://avatars3.githubusercontent.com/u/1?s=460&v=4",
            "https://github.com/octocat.png", "https://github.com/octocat.png?size=100", "https://www.github.com/Octo-Cat.PNG",
        )
        assertPictures(
            "https://user-images.githubusercontent.com/1/a.png", "https://github.com/o/r/releases/download/v1/a.png",
            "https://github.com/user-attachments/assets/0a1b",
        )
    }

    @Test
    fun `头像：gravatar`() {
        assertAvatars("https://www.gravatar.com/avatar/0a1b?s=200", "https://secure.gravatar.com/avatar/0a1b", "https://gravatar.com/avatar/0a1b.png")
        assertPictures("https://gravatar.com/images/hero.png")
    }

    @Test
    fun `头像：opencollective 的单个头像`() {
        assertAvatars(
            "https://opencollective.com/babel/sponsor/0/avatar.svg", "https://opencollective.com/babel/backer/12/avatar",
            "https://opencollective.com/babel/tiers/gold/0/avatar.svg?avatarHeight=100",
            "https://images.opencollective.com/acme/0a1b2c/logo/256.png", "https://images.opencollective.com/someone/avatar.png",
            "https://images.opencollective.com/someone/0a1b2c/avatar/256.png?height=100",
        )
        assertPictures("https://opencollective.com/static/images/hero.png", "https://images.opencollective.com/acme/0a1b2c/background.png")
    }

    @Test
    fun `头像：拼好的头像墙`() {
        assertAvatars(
            "https://contrib.rocks/image?repo=o/r", "https://opencollective.com/babel/contributors.svg?width=890&button=false",
            "https://opencollective.com/babel/backers.svg?width=890", "https://opencollective.com/babel/sponsors.svg",
            "https://opencollective.com/babel/tiers/gold-sponsors.svg?avatarHeight=100",
            "https://openomy.app/svg?repo=o/r&chart=bubble",
        )
        assertPictures("https://contrib.rocks/hero.png", "$RAW/docs/contributors.svg", "$RAW/avatar/shot.png")
    }

    @Test
    fun `一片赞助者头像：名字和空白都不留，正经的图还在`() {
        val people = (1..100).joinToString("") { "<a href=\"https://github.com/u$it\"><img src=\"https://github.com/u$it.png\" width=\"60px\" alt=\"用户 $it\" /></a>" }
        assertEquals(
            listOf("## 赞助者", "图0", "## 用法"),
            outlineOf("## 赞助者\n\n<p align=\"center\">\n$people\n</p>\n\n![演示](demo.gif)\n\n## 用法", REPO),
        )
        assertEquals(
            "表格里的也一样",
            listOf("之后"),
            outlineOf("| [![甲](https://github.com/a.png)](https://github.com/a) | ![乙](https://github.com/b.png) |\n|---|---|\n\n之后", REPO),
        )
    }

    @Test
    fun `代码和注释里的图片写法不算图`() {
        val body = "```md\n![a](a.png)\n<img src=\"b.png\">\n```\n\n行内 `![c](c.png)`\n\n    ![d](d.png)\n\n" +
            "<pre><img src=\"e.png\"></pre>\n\n<!-- ![f](f.png) <img src=\"g.png\"> -->\n\n- 项\n\n  ```\n  ![h](h.png)\n  ```"
        assertUntouched(body, parseBody(body, REPO))
        assertEquals("代码外面的照常", listOf("$RAW/real.png"), urlsOf("$body\n\n![](real.png)"))
    }

    // MARK: 引用式与去重

    @Test
    fun `引用式图片认得出，标签不分大小写`() {
        val body = "![甲][Pic One]\n\n![pic two][]\n\n![pic two]\n\n[pic one]: a.png \"题\"\n[Pic Two]: <b.png>"
        assertEquals(listOf(BodyImage("$RAW/a.png", caption = "甲"), BodyImage("$RAW/b.png", caption = "pic two")), imagesOf(body))
    }

    @Test
    fun `同一地址只算一张，每处引用都指向它`() {
        val content = parseBody("![甲](a.png)\n\n![乙](b.png)\n\n<img src=\"./a.png\">\n\n![丙](/a.png)", REPO)
        assertEquals(listOf("$RAW/a.png", "$RAW/b.png"), content.images.map { it.url })
        assertEquals(listOf(0, 1, 0, 0).map { BodySegment.Image(it) }, content.segments)
        assertEquals("图注以首次出现的为准", "甲", content.images[0].caption)
    }

    // MARK: 图注

    @Test
    fun `图注：先 alt，再上方最近的标题，都没有就空`() {
        assertEquals("架构 图", captionOf("## 安装\n\n![架构 **图**](a.png)"))
        assertEquals("安装 步骤", captionOf("# 总览\n\n## 安装 **步骤** ##\n\n文字\n\n![](a.png)\n\n## 后面的标题"))
        assertEquals("用法", captionOf("# 总览\n\n<h2 align=\"center\">用<b>法</b></h2>\n\n<img src=\"a.png\">"))
        assertEquals("概览", captionOf("概览\n====\n\n![](a.png)"))
        assertEquals("图在标题里，标题就是图注", "项目名", captionOf("# <img src=\"a.png\" width=\"80\"> 项目名"))
        assertNull(captionOf("![](a.png)\n\n# 下方的标题"))
    }

    @Test
    fun `alt 只是文件名或地址时不当图注`() {
        for (alt in listOf("", "  ", "a-1.png", "Shot 2024.PNG", "a-1", "https://example.com/x", "docs/a-1.png", "image")) {
            assertEquals("alt=「$alt」", "标题", captionOf("# 标题\n\n<img src=\"docs/a-1.png\" alt=\"$alt\">"))
        }
        assertEquals("中文文件名是人起的，留着", "架构图", captionOf("# 标题\n\n![架构图](架构图.png)"))
    }

    // MARK: 链接

    @Test
    fun `带链接的图取到链接，相对链接换成 blob 页`() {
        fun linkOf(markdown: String) = imagesOf(markdown).single().link
        assertEquals("https://example.com/x?a=1&b=2", linkOf("[![](a.png)](https://example.com/x?a=1&b=2)"))
        assertEquals("相对链接换成 blob 页", "https://github.com/owner/Repo/blob/HEAD/docs/a.md#用法", linkOf("[![](a.png)](docs/a.md#用法)"))
        assertEquals("https://github.com/owner/Repo/blob/HEAD/docs/a.md", linkOf("<a href=\"/docs/a.md\">\n  <img src=\"a.png\">\n</a>"))
        assertEquals("链接和图之间隔着空行", "https://example.com", linkOf("<a href=\"https://example.com\">\n\n![](a.png)\n\n</a>"))
        assertEquals("链接里还有文字", "https://example.com", linkOf("[![](a.png) 看这里](https://example.com)"))
        assertNull("页内锚点去不了", linkOf("[![](a.png)](#安装)"))
        assertNull(linkOf("[文字](https://example.com) ![](a.png)"))
        assertEquals(
            "别的站点按原页面补全",
            "https://example.com/blog/next",
            imagesOf("[![](a.png)](next)", "https://example.com/blog/post").single().link,
        )
    }
}
