import Foundation
import SystemConfiguration

enum PingTarget: String, CaseIterable {
  case gateway = "Gateway"
  case external = "External"
  static let publicIP = "168.126.63.1"

  static func router(_ iface: String) -> String? {
    guard !iface.isEmpty,
      let store = SCDynamicStoreCreate(nil, "RoamingMonitor" as CFString, nil, nil),
      let services = SCDynamicStoreCopyMultiple(
        store, nil, ["State:/Network/Service/[^/]+/IPv4"] as CFArray) as? [String: [String: Any]]
    else { return nil }
    for entry in services.values where entry["InterfaceName"] as? String == iface {
      if let ip = entry["Router"] as? String, inet_addr(ip) != INADDR_NONE, ip != "0.0.0.0" {
        return ip
      }
    }
    return nil
  }

  func measure(_ iface: String, _ seq: Int, _ segment: Int, _ origin: Double) -> Row {
    let address = self == .external ? Self.publicIP : Self.router(iface)
    return Self.echo(iface, address, rawValue, seq, segment, origin)
  }

  // One outstanding request per target. The socket is restricted to the selected interface.
  static func echo(
    _ iface: String, _ ip: String?, _ label: String, _ seq: Int, _ segment: Int, _ origin: Double
  ) -> Row {
    var row = Row(
      kind: "ping", t: nowMS() - origin, source: label, interfaceID: iface, segment: segment,
      target: ip, seq: seq, result: "invalid")
    func invalid(_ message: String) -> Row {
      row.reason = message
      return row
    }
    var index = if_nametoindex(iface)
    guard index != 0 else { return invalid("Wi-Fi 인터페이스 없음") }
    guard let ip else { return invalid("IPv4 게이트웨이 없음") }
    let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
    guard fd >= 0 else { return invalid(String(cString: strerror(errno))) }
    defer { close(fd) }
    guard
      setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &index, socklen_t(MemoryLayout.size(ofValue: index)))
        == 0
    else { return invalid(String(cString: strerror(errno))) }
    var dest = sockaddr_in()
    dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    dest.sin_family = sa_family_t(AF_INET)
    guard inet_pton(AF_INET, ip, &dest.sin_addr) == 1 else { return invalid("IPv4 주소 오류") }
    let id = UInt16.random(in: 1...65535)
    var packet: [UInt8] = [
      8, 0, 0, 0, UInt8(id >> 8), UInt8(id & 255), UInt8((seq >> 8) & 255), UInt8(seq & 255),
    ]
    packet += Array(UUID().uuidString.utf8)
    var sum = 0
    for i in stride(from: 0, to: packet.count, by: 2) {
      sum += Int(packet[i]) * 256 + Int(packet[i + 1])
    }
    while sum > 65535 { sum = (sum & 65535) + (sum >> 16) }
    let checksum = 65535 - sum
    packet[2] = UInt8(checksum >> 8)
    packet[3] = UInt8(checksum & 255)
    let start = nowMS()
    let sent = withUnsafePointer(to: &dest) { ptr in
      ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        sendto(
          fd, packet, packet.count, MSG_DONTWAIT, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    guard sent == packet.count else { return invalid(String(cString: strerror(errno))) }
    row.sent = start - origin
    row.path = iface
    var bytes = [UInt8](repeating: 0, count: 2048)
    var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
    while nowMS() - start < 900 {
      let status = poll(&p, 1, Int32(max(1, ceil(900 - (nowMS() - start)))))
      if status == 0 { break }
      if status < 0 {
        if errno == EINTR { continue }
        return invalid(String(cString: strerror(errno)))
      }
      var peer = sockaddr_in()
      var size = socklen_t(MemoryLayout<sockaddr_in>.size)
      let count = withUnsafeMutablePointer(to: &peer) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
          recvfrom(fd, &bytes, 2048, MSG_DONTWAIT, $0, &size)
        }
      }
      let end = nowMS()
      if count < 0 { return invalid(String(cString: strerror(errno))) }
      let offset = bytes[0] >> 4 == 4 ? Int(bytes[0] & 15) * 4 : 0
      guard peer.sin_addr.s_addr == dest.sin_addr.s_addr, count == packet.count + offset,
        bytes[offset] == 0, bytes[offset + 1] == 0,
        bytes[(offset + 6)..<count].elementsEqual(packet.dropFirst(6))
      else { continue }
      row.reply = end - origin
      row.t = end - origin
      row.result = end - start <= 900 ? "ok" : "late"
      if row.result == "ok" { row.rtt = end - start }
      return row
    }
    row.t = nowMS() - origin
    row.result = "lost"
    return row
  }
}
