import AppKit
import Foundation

// MARK: - Dia 实时 tab（批量收录来源：AppleScript 批量读，只读）

//
// 2026-11-27 本机实测（Dia 1.58.2，字典 /Applications/Dia.app/Contents/Resources/Dia.sdef）：
// - 形状：window → profiles（= 原 Arc 的 Space）→ tabs；application 层没有 profiles。
//   window.tabs 只含当前激活 Profile 的 tab，其余 Profile 必须走 profile j of w。
// - 批量属性读（id / title / URL / isPinned of every tab of profile j）全通，~960 tab 约 5s。
// - 必须用 AppleScript 语法：JXA 读 isPinned / active profile 报 -1700（类型转换）。
// - tell 块里 `tab` 是 Dia 字典的类名而不是制表符——字段分隔符改用 character id 1。
// - 本读取只读：不 focus / close / move 任何 tab，也不碰页面内容。

nonisolated struct DiaTab: Identifiable, Equatable, Sendable {
    var id: String
    var profile: String
    var title: String
    var url: String
    var isPinned: Bool

    var candidate: ImportCandidate {
        ImportCandidate(id: id, title: title, url: url, sourceTag: ImportSourceTag.diaProfile(profile))
    }
}

nonisolated enum DiaScripting {
    static let bundleID = "company.thebrowser.dia"

    /// 记录头 P = 一条 Profile（其后所有 T 属于它），T = 一个 tab。
    /// 字段顺序 id / pinned / URL / 标题——标题放最后：标题里的换行会顶出一行不以记录头
    /// 开头的内容，解析时并回上一条的标题即可，其余字段不受影响。
    static let script = """
    on run
    	set sep to character id 1
    	set outList to {}
    	tell application id "\(bundleID)"
    		set w to front window
    		set profs to profiles of w
    		repeat with j from 1 to count of profs
    			set pn to name of profile j of w
    			set end of outList to ("P" & sep & pn)
    			set tids to id of every tab of profile j of w
    			set turls to URL of every tab of profile j of w
    			set ttls to title of every tab of profile j of w
    			set tpins to isPinned of every tab of profile j of w
    			repeat with k from 1 to count of tids
    				set ps to "0"
    				if item k of tpins then set ps to "1"
    				set end of outList to ("T" & sep & (item k of tids) & sep & ps & sep & (item k of turls) & sep & (item k of ttls))
    			end repeat
    		end repeat
    	end tell
    	set outText to my joined(outList, linefeed)
    	return outText
    end run

    on joined(lst, delim)
    	set {oldDelim, AppleScript's text item delimiters} to {AppleScript's text item delimiters, delim}
    	set txt to lst as text
    	set AppleScript's text item delimiters to oldDelim
    	return txt
    end joined
    """

    private static let fieldSeparator: Character = "\u{1}"

    /// 解析脚本输出（单测面）。空行跳过；不以记录头开头的内容视为上一条标题的续行。
    static func parse(_ output: String) -> [DiaTab] {
        var tabs: [DiaTab] = []
        var profile = ""
        for line in output.split(separator: "\n", omittingEmptySubsequences: false) {
            guard !line.isEmpty else { continue }
            let fields = line.split(separator: fieldSeparator, maxSplits: 4, omittingEmptySubsequences: false).map(String.init)
            switch fields.first {
            case "P" where fields.count >= 2:
                profile = fields[1]
            case "T" where fields.count == 5:
                tabs.append(DiaTab(id: fields[1], profile: profile, title: fields[4], url: fields[3], isPinned: fields[2] == "1"))
            case _ where !tabs.isEmpty:
                tabs[tabs.count - 1].title += " " + line
            default:
                break
            }
        }
        return tabs
    }
}

nonisolated enum DiaTabReaderError: Error, Equatable {
    /// Dia 不在运行。不跑脚本——AppleScript 寻址未运行的应用会把它拉起来。
    case notRunning
    /// 用户拒绝过「Curator 控制 Dia」的自动化授权
    case denied
    case failed(String)
}

enum DiaTabReader {
    /// 首次执行会弹一次系统「自动化」授权（与热键兜底的 AppleScript 是同一条权限）。
    static func isRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: DiaScripting.bundleID).isEmpty
    }

    /// 读取全部 Profile 的全部 tab（约 5s / 千条）。
    static func readTabs() async throws -> [DiaTab] {
        guard isRunning() else { throw DiaTabReaderError.notRunning }
        let output = try await Task.detached(priority: .userInitiated) {
            try runScript(DiaScripting.script)
        }.value
        return DiaScripting.parse(output)
    }

    /// 同步执行 NSAppleScript（会阻塞到脚本返回，必须在主线程之外调用）。
    private nonisolated static func runScript(_ source: String) throws -> String {
        var errorInfo: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            throw DiaTabReaderError.failed("脚本编译失败")
        }
        // executeAndReturnError 失败时不抛也不回 nil：回一个空描述符，错误在 errorInfo 里
        let result = script.executeAndReturnError(&errorInfo)
        if errorInfo?["NSAppleScriptErrorNumber"] != nil {
            throw translate(errorInfo)
        }
        return result.stringValue ?? ""
    }

    /// 错误码只认两个有确定含义的：-1743 = 自动化授权被拒，-600 = 应用没在运行；
    /// 其余（含「Dia 没有打开的窗口」的 -1728）原样带系统说明上抛。
    private nonisolated static func translate(_ errorInfo: NSDictionary?) -> DiaTabReaderError {
        let number = (errorInfo?["NSAppleScriptErrorNumber"] as? Int) ?? 0
        let message = (errorInfo?["NSAppleScriptErrorMessage"] as? String) ?? "未知错误（\(number)）"
        return switch number {
        case -1743: .denied
        case -600: .notRunning
        default: .failed(message)
        }
    }
}
