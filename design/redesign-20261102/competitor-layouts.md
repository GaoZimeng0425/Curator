# 同类个人收藏/资料库产品主界面布局调研

调研日期:2026-11-03。调研员产出,只含事实与来源,不含方案建议。
所有截图直链均经 curl 验证可访问(HTTP 200,格式见标注)。标注梯级:
[官方文字] = 官方站点/文档原文;[官方截图] = 官方图床直链;[三方评测] = 第三方文章;[未确认] = 未能从来源核实。

---

## 1. Raindrop.io(全平台书签管理器)

### 布局事实
- 导航:左侧栏,含 Collections(嵌套"文件夹")+ Filters。官方文档原话:"Filters live in the sidebar and apply across your entire library. Click any filter to apply it — the bookmark list updates instantly." 未分类内容进内置收件箱 "Unsorted"。每个 collection 有独立图标与布局设置。[官方文字, https://help.raindrop.io/filters.md / collections.md]
- 内容排列:默认列表。"Bookmarks are displayed as a list by default, but each collection has its own view settings. Switch to a grid or moodboard for visual collections, hide titles or tags." 视图切换入口在右上角("Tap … in the top right corner … Choose preferred layout and visible details")。首页营销页另列四种视图:Grid / Headlines / Masonry / List。[官方文字, help.raindrop.io/collections.md § Customizing the view;raindrop.io 首页]
- 搜索:主界面顶部搜索框("Click the search field at the top of the page");结果按类型分组;可在搜索下拉中限定 "In current collection";支持浏览器地址栏 `rd` + Tab 快捷搜索。[官方文字, https://help.raindrop.io/using-search.md]
- 条目详情/编辑:编辑书签有专门界面(文档配图 bookmark-edit.png);条目可在应用内预览文章/视频("Read articles, view videos, and browse the web without ever leaving your library")。详情打开方式(浮层 vs 跳页)文档未明说。[官方文字 raindrop.io;详情形态未确认]
- 采集入口:浏览器扩展(建议固定到工具栏)、右键保存、移动端 share sheet;无全局热键表述。[官方文字, https://help.raindrop.io/quickstart.md]

### 截图直链(PNG,mintcdn 官方文档图床,均验证 200)
- 主界面(左栏 Filters + 内容区):https://mintcdn.com/raindropio-0c6b7ca1/g7d24I8ROfahz7TM/assets/filters.png(实测 1532x900)
- Collection 内筛选:https://mintcdn.com/raindropio-0c6b7ca1/g7d24I8ROfahz7TM/assets/filters-in-collection.png
- 顶部搜索结果:https://mintcdn.com/raindropio-0c6b7ca1/g7d24I8ROfahz7TM/assets/search-results.png
- 视图/布局切换菜单:https://mintcdn.com/raindropio-0c6b7ca1/g7d24I8ROfahz7TM/assets/appearance-view.png
- 官网 og:image(JPG, 1286x726,已下载验证):https://raindrop.io/_next/static/media/screenshot.e362c4f5.jpg
- 来源页:https://help.raindrop.io/filters 、https://help.raindrop.io/using-search 、https://help.raindrop.io/collections 、https://raindrop.io/

---

## 2. Eagle / eagle.cool(设计师素材库,Win/Mac 桌面端)

### 布局事实
- 三栏布局:左侧 sidebar + 中间浏览区 + 右侧 Inspector。Eagle 4 官方博客:"The 'Inspector' on the right sidebar in Eagle 4 is designed with a focus on improving detail"。第三方评测原话:"viewing area in the middle, sidebar on the left, inspector on the right"。[官方文字 https://en.eagle.cool/blog/post/eagle4;三方评测 https://valentinkossenko.com/why-content-creators-love-the-eagle-app]
- 左栏内容:文件夹/子文件夹(可彩色标记)+ Smart Folder + 标签。Eagle 4:"A new sidebar now provides a quick overview of tag groups and filters, streamlining the search for specific tags." Smart Folder 官方定义:"Automatically organize assets by name, tag, color, format."[官方文字, eagle4 博客;eagle.cool 首页]
- 内容排列:图片瀑布/网格浏览;支持"无需双击"快速浏览多格式("Browse: Smoothly fly through formats without double-clicking")。密度可调(评测提及)。[官方文字 eagle.cool 首页]
- 条目详情:右侧 Inspector 面板显示元数据;Eagle 4 插件可在右侧栏直接看直方图。另有图片上直接批注(Annotate)、评分(Rating)。[官方文字, eagle4 博客 + eagle.cool 首页]
- 采集入口:浏览器扩展(拖拽/批量保存/截图/一键 HD 下载)、Alt+右键保存、剪贴板粘贴、拖放。[官方文字, eagle.cool 首页]

### 截图直链(PNG,r2-web.eagle.cool 官方首页 hero 轮播,实测 2400x1500)
- 主界面(UI 分类数据):https://r2-web.eagle.cool/carousel-media/home-hero-ui-en.png(已下载验证)
- 主界面(摄影分类数据):https://r2-web.eagle.cool/carousel-media/home-hero-photograph-en.png(验证 200)
- 主界面(插画分类数据):https://r2-web.eagle.cool/carousel-media/home-hero-illustration-en.png(验证 200)
- 官方 og:image:https://en.eagle.cool/images/og-image-en.png(验证 200)
- 注:hero 为同一主界面加载不同分类数据的轮播图,共 12+ 张,文件名模式 `home-hero-<category>-en.png`(ai/audio/font/gif/icon/motion/packaging/ui/photograph/illustration/interior/game/char)。Eagle 4 博文另有界面图但为 webp。
- 来源页:https://eagle.cool/ 、https://en.eagle.cool/blog/post/eagle4

---

## 3. mymind(mymind.com,订阅制"第二大脑")

### 布局事实
- 导航:无文件夹、无手动标签。"Folders are dead. This is your personal search engine." 保存后 "magically organized and visualized for you";有 Smart Spaces(按自定义规则自动分区的空间)与 "Top of Mind" 置顶空间。[官方文字, https://mymind.com/]
- 内容排列:瀑布流/情绪板式视觉网格(官方以 moodboard 为核心卖点 "Generate moodboards in seconds";评测综述称 "Pinterest-like masonry grid")。[官方文字 mymind.com/how;三方综述]
- 搜索:联想式搜索,支持按颜色/关键词/品牌/日期("Search by color, keyword, brand, date"),OCR 图片内文字可搜。[官方文字, mymind.com/how]
- 条目详情:点击进入 Focus Mode / 阅读模式(提取正文去广告);详情打开形态官方页未描述。[官方文字 mymind.com;详情形态未确认]
- 采集入口:浏览器扩展(Chrome/Edge/Safari)一键保存;iOS/Android 应用;官网强调 "Save anything with a click and stay in the flow"。[官方文字, mymind.com 与 mymind.com/browser-extensions]

### 截图直链
- 官网主视觉(JPG,实测 2048x1024,已下载;官网 2023 版界面图,内容未经视觉核实):https://mymind.com/assets/uploads/2023/05/Mymind_2023_T.jpg
- 官网次图(JPG, 1024x538):https://mymind.com/assets/uploads/2023/05/Mymind_2023_F-1024x538.jpg
- 第三方截图库 nicelydone.club(原始 PNG 直链,均验证 200,内容为产品多屏界面):
  - https://assets.nicelydone.club/f/091836a9-0a93-41f5-8bf9-62c54676904f.png(实测 611KB)
  - https://assets.nicelydone.club/f/2d16c501-18f1-4eaa-b1a5-39080847e038.png(实测 346KB)
  - https://assets.nicelydone.club/f/dc6fff7c-169b-43fe-819f-d203d4e38248.png(实测 191KB)
  - 该库共 12 张,页面:https://nicelydone.club/examples/apps/mymind/screens
- 官方首页无静态大截图,主展示为视频(官网 /videos)。
- 来源页:https://mymind.com/ 、https://mymind.com/how 、https://nicelydone.club/examples/apps/mymind/screens

---

## 4. Are.na(are.na,协作/个人知识收集,Web)

### 布局事实
- 模型:内容单位为 block(图片/链接/文本/文件),容器为 channel(可互相连接)。"Your content lives in channels — containers that are editable, arrangeable and searchable."[官方文字, https://www.are.na/ + help.are.na]
- 导航/主界面:核心浏览界面即 channel 页——顶部为 channel 标题/描述/协作者区,内容区为 block 网格(官方文档图注 "A view of blocks in a grid");"+ New Channel" 按钮在屏幕右上角("click the '+ New Channel' button at the top right of the screen")。channel 内拖拽 block 左上角手动排序。公开 channel 页有 Grid/Table 与 1/2 列切换(搜索摘要证据,梯级较低);Table view、Reader mode、Pin、scoped search 为 Premium 功能(官方文档 premium 列表)。[官方文字, help.are.na/docs/getting-started/channels.md、blocks.md、readme.md]
- 搜索:全局搜索 "search across your channels, your network, and all of Are.na";scoped search 为 Premium。[官方文字, are.na 首页 + help.are.na premium-features]
- 条目详情:block 可点击查看;changelog 搜索结果提及 lightbox(未在官方文档正文确认具体形态)。[未确认]
- 登录后首页 feed 布局:官方文档未描述,未能核实。[未确认]
- 采集入口:Chrome/Firefox/Safari 浏览器扩展;拖文件入 channel;粘贴;API。[官方文字, help.are.na/docs/getting-started/blocks/adding-blocks.md]

### 截图直链(PNG,GitBook 官方文档图床,均验证 200)
- Channel 页完整界面(实测 3472x2592):https://3477914774-files.gitbook.io/~/files/v0/b/gitbook-x-prod.appspot.com/o/spaces%2FYHdbQfmTtGrkgTWzb7VG%2Fuploads%2Fdsq5fTTSb0jrhzajrPsQ%2FScreenshot%202024-01-22%20at%206.22.52%E2%80%AFPM.png?alt=media&token=882f2ec7-6f46-4a28-a800-5500e1129d74
- Blocks 网格视图:https://3477914774-files.gitbook.io/~/files/v0/b/gitbook-x-prod.appspot.com/o/spaces%2FYHdbQfmTtGrkgTWzb7VG%2Fuploads%2FqQNfBnKpV5eams5HEAm6%2FScreenshot%202024-01-22%20at%203.55.36%E2%80%AFPM.png?alt=media&token=103d88a1-e319-4667-8624-fb912b51266a
- 来源页:https://help.are.na/docs/getting-started/channels 、https://help.are.na/docs/getting-started/blocks

---

## 5. Anybox(anybox.app,Mac/iOS 书签管理,原生 AppKit)

### 布局事实
- 导航:左侧栏含嵌套标签与文件夹 + Smart Lists("Categorize bookmarks with nested tags and folders";"Automatically organize bookmarks with attributes like URL and added date")。[官方文字, https://anybox.app/]
- 内容排列:三种视图样式 Cards view / List view / Icons view("View Styles: Cards view, List view, Icons view…");官方截图页将 Cards View 列为第一张默认展示。[官方文字 anybox.app;官方截图页 alt 标注]
- 搜索/筛选:Quick Find——系统级快速搜索浮层(官方截图为窄长浮窗,max-width 360px),可打开或分享链接;另有应用内搜索。Smart Lists 属侧栏筛选。[官方文字 + 官方截图 alt, anybox.app/screenshots]
- 条目详情:macOS 端详情打开方式未见官方文档描述;iOS 端有 detail-screen 截图。[未确认(桌面端)]
- 采集入口:Quick Save(自动抓当前标签页信息)、系统 Share Menu/Share Extension、菜单栏图标版("Also a menu bar icon version")、AnyDock 桌面浮动书签栏、Raycast/Alfred/PopClip/SingleFile 扩展、MCP。[官方文字, anybox.app]

### 截图直链(PNG,anybox.app 官方截图页,实测 2272x1424)
- Cards 视图主界面:https://anybox.app/screenshots/en/cards-view.png(已下载验证)
- Icons 视图:https://anybox.app/screenshots/en/icons-view.png
- Smart List 界面:https://anybox.app/screenshots/en/smart-list.png
- Quick Find 浮层:https://anybox.app/screenshots/en/quick-find.png
- 来源页:https://anybox.app/screenshots 、https://anybox.app/

---

## 6. GoodLinks(goodlinks.app,Mac/iOS 稍后读,买断制)

### 布局事实
- 导航:左侧栏为标签(可展开)+ 星标/未读等智能入口;MacStories 评测原话提及 "articles onto tags in the sidebar to quickly assign tags";iPad 版 2020 年起为三栏:侧栏标签 + 中间链接列表 + 第三栏阅读视图。组织模型 = 标签 + 星标("Tame a large list with tags and starred articles"),无文件夹。[官方文字 goodlinks.app;三方评测 MacStories]
- 内容排列:链接列表(标题+摘要),阅读视图为 readability 模式提取正文;四种主题、字体/间距可调。[官方文字 goodlinks.app;三方评测 MacStories]
- 搜索:应用内搜索覆盖标题/作者/描述/正文;Focus filters 可按标签过滤显示。[官方文字, goodlinks.app]
- 条目详情:阅读视图即详情(第三栏/独立阅读界面);Mac 早期版需在应用内点工具栏 + 按钮添加链接(MacStories 2020,现状可能已改)。[三方评测 MacStories 2020,时效注意]
- 采集入口:Share Extension(有 Quick Save 模式)、Safari/Chrome/Firefox 浏览器扩展扩展工具栏按钮;支持 iCloud 或本地 API 两种连接模式。[官方文字, https://goodlinks.app/help/how-to-save/]

### 截图直链
- Mac App Store 官方截图(JPG, 2040x1148,5 张全部验证 200;来源页 https://apps.apple.com/us/app/goodlinks/id1474335294):
  - https://is1-ssl.mzstatic.com/image/thumb/Features/v4/21/bc/dd/21bcdd77-9686-4716-76d8-97ba47019ae5/a0fc758d-b39a-403b-aaad-cfb927e1a3ef.png/2040x1148sr-60.jpg
  - https://is1-ssl.mzstatic.com/image/thumb/Features/v4/48/7f/3c/487f3c95-d3d5-ae0b-7ebc-c26f5678f536/0d7f7598-2e7c-4659-8c2f-c18ca0c7c5e8.png/2040x1148sr-60.jpg
  - https://is1-ssl.mzstatic.com/image/thumb/Features/v4/4c/b5/8b/4cb58ba9-9e51-6940-5c01-a4aff0220f38/316cc1b6-536b-4a3f-8ae9-cee52f88c7cc.png/2040x1148sr-60.jpg
  - https://is1-ssl.mzstatic.com/image/thumb/Features/v4/a2/02/bf/a202bfa5-30ce-a8a5-21a7-d95ce4b664cd/5804311f-f823-4bc7-891f-31cfac1f9c62.png/2040x1148sr-60.jpg
  - https://is1-ssl.mzstatic.com/image/thumb/Features/v4/fc/aa/86/fcaa867c-877d-7be5-edca-37fd5001a71c/e6718509-7958-476b-92f9-133aec300450.png/2040x1148sr-60.jpg
  - 注:mzstatic 直链格式为 `…/<uuid>.png/<宽x高>sr-60.jpg`,尺寸可换(1020x574sr-60.jpg 亦验证 200)。
- MacStories 评测截图(PNG,验证 200;来源页 https://www.macstories.net/reviews/goodlinks-review-a-flexible-read-it-later-link-manager-packed-with-automation-options/):
  - https://cdn.macstories.net/001/2020-06-09-22-06-03.png
  - https://cdn.macstories.net/001/2020-06-10-14-34-23.png
  - (该文共 20+ 张,文件名模式 `2020-06-*-*.png`,2020 年 UI,时效注意)
- 来源页:https://goodlinks.app/ 、https://goodlinks.app/help/how-to-save/ 、MacStories 评测(上链)

---

## 7. Zotero(补充:开源文献资料库,三窗格布局参照)

### 布局事实(全部出自官方 Quick Start Guide 原文)
- 导航:左 pane = "My Library"(全部条目)+ 用户自建 Collection 文件夹 + 保存的搜索(Saved Searches,自动更新);左栏底部为 tag selector("Tags are added or removed with the tag selector at the bottom of the left pane")。[官方文字, https://www.zotero.org/support/quick_start_guide]
- 内容排列:中 pane = 条目列表("Items appear in Zotero's center pane")。[官方文字, 同上]
- 条目详情:右 pane = 选中条目的元数据/笔记/标签("Metadata can then be added by hand in the right-hand pane";"Notes … through the Notes tab in the right-hand pane")。即选中即显、非浮层。[官方文字, 同上]
- 搜索:顶部搜索框;spyglass 图标打开 Advanced Search 窗口做复杂检索。[官方文字, 同上]
- 采集入口:浏览器 connector 扩展(地址栏旁保存图标,单条/多条捕获)。[官方文字, 同上]

### 截图直链(PNG,zotero.org 官方,验证 200)
- Collections(左栏):https://www.zotero.org/static/images/support/quick_start/small/collections.png
- Items 列表(中栏):https://www.zotero.org/static/images/support/quick_start/small/items.png
- 说明:官方仅提供 small 尺寸;大图路径(去掉 small/)不存在(实测返回 HTML 404 页)。
- 来源页:https://www.zotero.org/support/quick_start_guide

---

## 与 Curator 现状的粗对应(事实对照,非建议)

- Curator = 左侧栏(五类分区+标签+状态)+ 工具栏 + 卡片网格 + 详情浮层。
- 同类中最接近 Curator"左栏分区 + 网格"结构的是:Eagle(左栏文件夹/智能文件夹/标签组 + 网格 + 右侧 Inspector 三栏)、Anybox(左栏嵌套标签/文件夹 + Smart Lists + Cards/Icons/List 视图)。
- Raindrop 左栏放的是 Collections + Filters(动态筛选,非固定分类),且每个 collection 可有独立视图。
- mymind 与 Are.na 走"无文件夹/弱文件夹 + 网格 feed"路线;GoodLinks 走"标签侧栏 + 列表 + 阅读栏"三栏。
- 唯一确认采用"右侧详情面板"的是 Eagle(Inspector)与 Zotero(右 pane);Raindrop/Anybox 桌面端详情形态本次未核实到官方描述;GoodLinks 详情即阅读视图。

## 附:未采用/未完成项

- Billfish、Dropmark:未调研(时间控制,7 个已达上限);如需可后续补。
- mymind 官网 2023 图与 nicelydone 截图的具体画面内容未经视觉模型核实(本地分析工具对远程签名 URL 报错);URL 有效性与来源已验证,内容以来源页自述为准。
- Are.na 登录后首页 feed、Raindrop 桌面端详情浮层形态:官方来源未覆盖,标注 [未确认]。
