import Darwin
import Foundation
import SystemConfiguration

// MARK: - 连接方式与准入（方案照 remotesync：每台设备各选一种网；接收端只认「谁能连进来」这一个接口）

// 2026-12-19 用户：「目前电脑里已经把 tailscale 删除，不允许使用，使用 remotesync 里的方案，做成可以使用
// tailscale / 飞连的方案」。此前这里写死 Tailscale：只绑 tailnet 地址、没有 Tailscale 就降级。

/// 这台 Mac 用哪种网络见手机。每台设备各选各的，不上线；缺省 Tailscale（与 remotesync 同一缺省）。
/// 存在 UserDefaults，原始值与 remotesync 同一对小写串。
nonisolated enum RemoteReadConnectionMode: String, CaseIterable, Sendable {
    case tailscale
    case feilian

    static let defaultsKey = "remoteRead.connectionMode"

    var title: String {
        switch self {
        case .tailscale: "Tailscale"
        case .feilian: "飞连"
        }
    }

    /// 没存过或不认识的都是缺省
    static func fromStored(_ raw: String?) -> Self {
        raw.flatMap { Self(rawValue: $0) } ?? .tailscale
    }

    /// 这种连接方式下的网。加一种网只要加一个实现 RemoteReadAdmission 的类型、在这里登记一行，
    /// 接收端不用改
    var network: any RemoteReadAdmission {
        switch self {
        case .tailscale: TailscaleNetwork()
        case .feilian: FeilianNetwork()
        }
    }

    /// 这种连接方式下的链路：这台 Mac 在这种网上的地址、没有地址时该说的话。
    /// [addresses] 是本机网卡上的 IPv4，[defaultInterface] 是当前默认网络那张网卡；默认真读系统，测试里传定死的
    func link(
        addresses: @escaping @Sendable () -> [InterfaceAddress] = { LocalAddresses.systemAddresses() },
        defaultInterface: @escaping @Sendable () -> String? = { LocalAddresses.defaultInterfaceName() }
    ) -> any RemoteReadNetworkLink {
        switch self {
        case .tailscale: TailscaleLink(addresses: addresses)
        case .feilian: FeilianLink(addresses: addresses, defaultInterface: defaultInterface)
        }
    }
}

/// 谁能连进来。接收端在连接一建立时就问它，换了连接方式立刻按新的判，不用重启监听。
/// 不放行时回给对方的那句话由这种网自己带着
nonisolated protocol RemoteReadAdmission: Sendable {
    func admits(_ address: String) -> Bool
    var rejectionMessage: String { get }
}

/// Tailscale 网络：放行 `100.64.0.0/10` 和 `fd7a:115c:a1e0::/48`
nonisolated struct TailscaleNetwork: RemoteReadAdmission {
    var rejectionMessage: String { "只接受来自 Tailscale 网络的连接" }

    func admits(_ address: String) -> Bool {
        NetPolicy.isAllowed(address, trusted: NetPolicy.isTailscale)
    }
}

/// 飞连网络：放行 IPv4 私网。飞连分给设备的虚拟地址取在公司自己选的私网网段里，
/// 两台设备在同一个局域网里时也是这些网段
nonisolated struct FeilianNetwork: RemoteReadAdmission {
    var rejectionMessage: String { "只接受来自飞连或局域网的连接" }

    func admits(_ address: String) -> Bool {
        NetPolicy.isAllowed(address, trusted: NetPolicy.isPrivate)
    }
}

// MARK: - 地址判定

/// 准入用的地址判定：解析照 Darwin 的 `inet_pton`，IPv4-mapped IPv6 按 IPv4 判。与 remotesync 的
/// `NetPolicy` 同一组规则，Android 端 `ConnectionPayload` 的 host 判定是它的 IPv4 子集
nonisolated enum NetPolicy {
    nonisolated enum Address {
        case v4([UInt8])
        case v6([UInt8])
    }

    nonisolated enum IPv4 {
        static func mapped(from v6: [UInt8]) -> [UInt8]? {
            guard v6.count == 16, Array(v6[0 ... 9]).allSatisfy({ $0 == 0 }),
                  v6[10] == 0xFF, v6[11] == 0xFF else { return nil }
            return Array(v6[12 ... 15])
        }
    }

    /// 回环两种网都放行（本机自测用），其余的看那种网自己的网段。解析不了的一律不放行
    static func isAllowed(_ host: String, trusted: (Address) -> Bool) -> Bool {
        guard let address = parse(host) else { return false }
        switch address {
        case .v4:
            return isLoopback(address) || trusted(address)
        case let .v6(bytes):
            if let mapped = IPv4.mapped(from: bytes) {
                return isLoopback(.v4(mapped)) || trusted(.v4(mapped))
            }
            return isLoopback(address) || trusted(address)
        }
    }

    /// 一张地址在不在某种网的网段里，回环不算；IPv4-mapped IPv6 按 IPv4 判
    static func lies(_ raw: String, within trusted: (Address) -> Bool) -> Bool {
        guard let address = parse(raw) else { return false }
        if case let .v6(bytes) = address, let mapped = IPv4.mapped(from: bytes) {
            return trusted(.v4(mapped))
        }
        return trusted(address)
    }

    /// Tailscale 网段的地址：`100.64.0.0/10` 或 `fd7a:115c:a1e0::/48`，回环不算
    static func isTailscaleAddress(_ raw: String) -> Bool {
        lies(raw, within: isTailscale)
    }

    /// 私网 IPv4：`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`（含 IPv4-mapped 写法）；纯 IPv6 永远不是
    static func isPrivateIPv4(_ raw: String) -> Bool {
        lies(raw, within: isPrivate)
    }

    /// 100.64.0.0/10
    static func isTailscaleV4(_ v4: [UInt8]) -> Bool { v4[0] == 100 && (64 ... 127).contains(v4[1]) }

    /// fd7a:115c:a1e0::/48
    static func isTailscaleV6(_ v6: [UInt8]) -> Bool {
        Array(v6[0 ... 5]) == [0xFD, 0x7A, 0x11, 0x5C, 0xA1, 0xE0]
    }

    /// 10.0.0.0/8、172.16.0.0/12、192.168.0.0/16
    static func isPrivateV4(_ v4: [UInt8]) -> Bool {
        v4[0] == 10 || (v4[0] == 172 && (16 ... 31).contains(v4[1])) || (v4[0] == 192 && v4[1] == 168)
    }

    static func isTailscale(_ address: Address) -> Bool {
        switch address {
        case let .v4(bytes): isTailscaleV4(bytes)
        case let .v6(bytes): isTailscaleV6(bytes)
        }
    }

    /// 纯 IPv6 不是私网，飞连只分 IPv4 地址
    static func isPrivate(_ address: Address) -> Bool {
        if case let .v4(bytes) = address { return isPrivateV4(bytes) }
        return false
    }

    private static func parse(_ raw: String) -> Address? {
        var text = raw.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("["), text.hasSuffix("]") {
            text = String(text.dropFirst().dropLast())
        }
        if let scope = text.firstIndex(of: "%") {
            text = String(text[..<scope])
        }
        var v4 = in_addr()
        if inet_pton(AF_INET, text, &v4) == 1 {
            return .v4(withUnsafeBytes(of: v4) { Array($0) })
        }
        var v6 = in6_addr()
        if inet_pton(AF_INET6, text, &v6) == 1 {
            return .v6(withUnsafeBytes(of: v6) { Array($0) })
        }
        return nil
    }

    private static func isLoopback(_ address: Address) -> Bool {
        switch address {
        case let .v4(bytes): isLoopbackV4(bytes)
        case let .v6(bytes): isLoopbackV6(bytes)
        }
    }

    private static func isLoopbackV4(_ v4: [UInt8]) -> Bool { v4[0] == 127 }

    private static func isLoopbackV6(_ v6: [UInt8]) -> Bool { v6[0 ... 14].allSatisfy { $0 == 0 } && v6[15] == 1 }
}

// MARK: - 本机地址

/// 本机网卡上的一张 IPv4 地址
nonisolated struct InterfaceAddress: Sendable, Hashable {
    let name: String
    let address: String
}

/// 这台 Mac 在当前连接方式下用哪个地址见手机（配对二维码、设置页）。纯函数收一张地址表，顺序就是传入的顺序，
/// 读系统的那一步单独一个函数，测试里注入列表
nonisolated enum LocalAddresses {
    private static func isTunnel(_ entry: InterfaceAddress) -> Bool { entry.name.hasPrefix("utun") }
    private static func isLoopback(_ entry: InterfaceAddress) -> Bool { entry.name.hasPrefix("lo") }
    private static func isPrivate(_ entry: InterfaceAddress) -> Bool { NetPolicy.isPrivateIPv4(entry.address) }

    /// 任何网卡上第一个 Tailscale 网段的 IPv4：Tailscale 的地址是固定的，不分隧道和普通网卡
    static func tailscale(_ addresses: [InterfaceAddress]) -> String? {
        addresses.first { NetPolicy.isTailscaleAddress($0.address) }?.address
    }

    /// 隧道网卡上第一个私网 IPv4，飞连分给这台 Mac 的地址
    static func tunnelPrivate(_ addresses: [InterfaceAddress]) -> String? {
        addresses.first { isTunnel($0) && isPrivate($0) }?.address
    }

    /// 普通网卡上的私网 IPv4：先取当前默认网络那张网卡上的（手机上蜂窝网卡的地址也是私网，
    /// 不能让它排在 Wi-Fi 前面），列表里没有这张网卡或它上面没有私网地址时，按传入顺序取第一个
    static func lanPrivate(_ addresses: [InterfaceAddress], defaultInterface: String? = nil) -> String? {
        if let defaultInterface,
           let onDefault = addresses.first(where: { $0.name == defaultInterface && !isLoopback($0) && isPrivate($0) })
        {
            return onDefault.address
        }
        return addresses.first { !isTunnel($0) && !isLoopback($0) && isPrivate($0) }?.address
    }

    /// 飞连方式下对外报的地址：先隧道后局域网，都没有是 nil
    static func advertised(_ addresses: [InterfaceAddress], defaultInterface: String? = nil) -> String? {
        tunnelPrivate(addresses) ?? lanPrivate(addresses, defaultInterface: defaultInterface)
    }

    /// 这台机器的工具链上 [CChar] 版的 String(cString:) 已弃用，截到 0 再解
    private static func text(_ buffer: [CChar]) -> String {
        let length = buffer.firstIndex(of: 0) ?? buffer.count
        return String(decoding: buffer[..<length].map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// 正在运行的接口上的 IPv4，顺序按系统给的
    static func systemAddresses() -> [InterfaceAddress] {
        var result: [InterfaceAddress] = []
        var start: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&start) == 0, let first = start else { return [] }
        defer { freeifaddrs(start) }
        var current: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = current {
            current = entry.pointee.ifa_next
            let flags = Int32(entry.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0,
                  let socket = entry.pointee.ifa_addr, socket.pointee.sa_family == UInt8(AF_INET)
            else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(socket, socklen_t(socket.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0
            else { continue }
            result.append(InterfaceAddress(name: String(cString: entry.pointee.ifa_name), address: text(host)))
        }
        return result
    }

    /// 当前默认网络那张网卡的名字，读不到是 nil。单独一个函数，测试里注入
    static func defaultInterfaceName() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "Curator" as CFString, nil, nil),
              let value = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
              let name = value["PrimaryInterface"] as? String
        else { return nil }
        return name
    }
}

// MARK: - 链路

/// 这台 Mac 在当前这种网上的情况。两种网各管各的，调用方只问它，不按连接方式分叉
nonisolated protocol RemoteReadNetworkLink: Sendable {
    /// 这种网上准入了谁（设置页「服务状态」的底注）
    var admissionNote: String { get }
    /// 这种网络上本机没有可用地址时，设置页说的那句（带该怎么办）
    var noAddressReason: String { get }
    /// 这台 Mac 在这种网络上可以对外报的地址。没有可用地址是 nil
    func ownAddress() -> String?
}

/// Tailscale 的链路：只看本机网卡上有没有 Tailscale 网段的地址（不依赖 tailscale 命令）
nonisolated struct TailscaleLink: RemoteReadNetworkLink {
    let addresses: @Sendable () -> [InterfaceAddress]

    var admissionNote: String {
        "只接受来自 Tailscale 网络的连接（100.64.0.0/10）；手机与这台 Mac 需登录同一 Tailscale 网络。"
    }

    var noAddressReason: String {
        "未检测到 Tailscale 接口（100.64.0.0/10）——请连上 Tailscale，或把连接方式换成飞连"
    }

    func ownAddress() -> String? {
        LocalAddresses.tailscale(addresses())
    }
}

/// 飞连的链路：读不到飞连自己的状态，只看本机网卡上有没有私网地址。
/// 飞连每次重连都会给设备换一个地址，所以这里每次现读
nonisolated struct FeilianLink: RemoteReadNetworkLink {
    let addresses: @Sendable () -> [InterfaceAddress]
    let defaultInterface: @Sendable () -> String?

    var admissionNote: String {
        "只接受来自私网地址的连接：手机与这台 Mac 都连着飞连，或者在同一个局域网里就能用；"
            + "同一个局域网里直连时不加密。"
    }

    var noAddressReason: String {
        "这台 Mac 现在没有可用于飞连的地址——请先连上飞连，或者连上一个局域网"
    }

    func ownAddress() -> String? {
        LocalAddresses.advertised(addresses(), defaultInterface: defaultInterface())
    }
}
