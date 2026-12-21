import CoreWLAN
import Foundation
import Network
import Security

func addresses(_ name: String) -> (String, Bool?) {
  var head: UnsafeMutablePointer<ifaddrs>?
  guard getifaddrs(&head) == 0, let head else { return ("", nil) }
  defer { freeifaddrs(head) }
  var result = [String]()
  var running: Bool?
  for ptr in sequence(first: head, next: { $0.pointee.ifa_next }) {
    let a = ptr.pointee
    guard String(cString: a.ifa_name) == name, let sa = a.ifa_addr else { continue }
    running = a.ifa_flags & UInt32(IFF_RUNNING) != 0
    if [AF_INET, AF_INET6].contains(Int32(sa.pointee.sa_family)) {
      var buf = [CChar](repeating: 0, count: 1025)
      if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &buf, 1025, nil, 0, NI_NUMERICHOST) == 0 {
        result.append(String(cString: buf))
      }
    }
  }
  return (result.joined(separator: " "), running)
}
protocol Provider { func read(_ c: Config) -> Row }
final class WLAN: NSObject, Provider, CWEventDelegate {
  let client = CWWiFiClient.shared()
  private let lock = NSLock()
  private var handler: ((String) -> Void)?
  var notify: ((String) -> Void)? {
    get {
      lock.lock()
      defer { lock.unlock() }
      return handler
    }
    set {
      lock.lock()
      handler = newValue
      lock.unlock()
    }
  }
  func bssidDidChangeForWiFiInterface(withName name: String) { notify?("BSSID") }
  func ssidDidChangeForWiFiInterface(withName name: String) { notify?("SSID") }
  func linkDidChangeForWiFiInterface(withName name: String) { notify?("Link") }
  func linkQualityDidChangeForWiFiInterface(withName name: String, rssi: Int, transmitRate: Double)
  { notify?("Quality") }
  func monitor() -> String {
    guard let task = SecTaskCreateFromSelf(nil),
      SecTaskCopyValueForEntitlement(task, "com.apple.wifi.events" as CFString, nil) as? Bool
        == true
    else { return "Polling • no events entitlement" }
    client.delegate = self
    do {
      for n in [2, 3, 5, 6] { try client.startMonitoringEvent(with: CWEventType(rawValue: n)!) }
      return "Hybrid"
    } catch {
      end()
      return "Polling • \(error.localizedDescription)"
    }
  }
  func end() {
    if client.delegate === self {
      try? client.stopMonitoringAllEvents()
      client.delegate = nil
    }
  }
  func read(_ c: Config) -> Row {
    var s = Row(kind: "sample", t: 0)
    guard let i = client.interface(), let name = i.interfaceName else {
      s.reason = "No interface"
      return s
    }
    s.interfaceID = name
    guard i.powerOn() else {
      s.reason = "Power off"
      return s
    }
    let a = i.bssid()?.lowercased()
    let ss = i.ssid()
    let ch = i.wlanChannel()
    let r = i.rssiValue()
    let n = i.noiseMeasurement()
    let rate = i.transmitRate()
    let power = i.transmitPower()
    let (ip, up) = addresses(name)
    s.ip = ip
    s.security = i.security().rawValue
    s.country = i.countryCode()
    s.phy = [1: "a", 2: "b", 3: "g", 4: "n", 5: "ac", 6: "ax", 7: "be"][i.activePHYMode().rawValue]
    guard a == i.bssid()?.lowercased(), ss == i.ssid(),
      ch?.channelNumber == i.wlanChannel()?.channelNumber
    else {
      s.reason = "Inconsistent"
      return s
    }
    if ch == nil && a == nil && r == 0 && up == false {
      s.reason = "Link down"
      return s
    }
    s.ssid = ss == "" ? nil : ss
    s.bssid = ["", "00:00:00:00:00:00", "02:00:00:00:00:00"].contains(a ?? "") ? nil : a
    if s.bssid == nil || s.ssid == nil { s.reason = "ID unavailable" }
    if (-126 ... -1).contains(r) { s.rssi = Double(r) }
    if (-126 ... -1).contains(n) { s.noise = Double(n) }
    if rate > 0 && rate.isFinite { s.tx = rate }
    if power > 0 { s.mw = Double(power) }
    if let ch {
      s.channel = ch.channelNumber
      s.band = [1: "2.4", 2: "5", 3: "6"][ch.channelBand.rawValue]
      s.width = [1: 20, 2: 40, 3: 80, 4: 160][ch.channelWidth.rawValue]
    }
    guard s.valid else { return s }
    let matches = c.radios.filter {
      $0.bssid.lowercased() == a && ($0.band == nil || $0.band == s.band)
    }
    s.alias = matches.first?.alias
    if let ap = matches.filter({
      $0.band != nil && ($0.timestamp ?? .distantFuture) <= Date() && $0.source?.isEmpty == false
        && $0.eirp != nil
    }).max(by: { $0.timestamp! < $1.timestamp! }) {
      s.eirp = ap.eirp
      s.eirpSource = ap.source
      s.eirpAgeSec = Date().timeIntervalSince(ap.timestamp!)
    }
    return s
  }
}
struct Ledger {
  var pending = [Int: Row](), expired = [Int: Row]()
  func packet(_ id: UUID, _ r: Row) -> Data {
    Data(
      "\(id)|\(r.seq!)|\(r.sent!.bitPattern)|".padding(toLength: 96, withPad: "_", startingAt: 0)
        .utf8)
  }
  mutating func receive(_ data: Data, _ c: Config, _ now: Double) -> Row? {
    guard data.count == 96, let str = String(data: data, encoding: .utf8) else { return nil }
    let parts = str.split(separator: "|")
    guard parts.count == 4, let k = Int(parts[1]), var r = pending[k] ?? expired[k],
      packet(c.id, r) == data
    else { return nil }
    pending[k] = nil
    expired[k] = nil
    r.reply = now
    r.t = now
    if now - r.sent! <= Double(c.timeout) {
      r.result = "ok"
      r.rtt = now - r.sent!
    } else {
      r.result = "late"
    }
    return r
  }
  mutating func tick(_ now: Double, _ timeout: Int) -> [Row] {
    var rows = [Row]()
    for (k, var r) in pending where now - r.sent! > Double(timeout) {
      r.result = "lost"
      r.t = r.sent! + Double(timeout)
      rows.append(r)
      expired[k] = r
      pending[k] = nil
    }
    expired = expired.filter { now - $0.value.t < 30000 }
    return rows
  }
}
final class Echo {
  let connection: NWConnection, c: Config, target: String, clock: () -> Double, emit: (Row) -> Void
  var ledger = Ledger(), ready = false, next = 0.0, k = 0, active = true, iface = "",
    status = "Waiting", segment: Int
  init(
    _ c: Config, _ target: String, _ q: DispatchQueue, _ segment: Int,
    _ clock: @escaping () -> Double, _ emit: @escaping (Row) -> Void
  ) {
    self.c = c
    self.target = target
    self.clock = clock
    self.emit = emit
    self.segment = segment
    let params = NWParameters.udp
    params.requiredInterfaceType = .wifi
    connection = NWConnection(
      host: .init(target), port: .init(rawValue: UInt16(c.port))!, using: params)
    connection.stateUpdateHandler = { [weak self] state in
      guard let self else { return }
      self.ready = false
      self.status = String(describing: state)
      if case .ready = state { self.ready = true }
    }
    connection.start(queue: q)
    listen()
  }
  func listen() {
    connection.receiveMessage { [weak self] data, _, _, err in
      guard let self, self.active else { return }
      if let data, var r = self.ledger.receive(data, self.c, self.clock()) {
        if self.route() != r.path {
          r.result = "invalid"
          r.reason = "Path changed"
          r.rtt = nil
        }
        self.emit(r)
      }
      if err == nil {
        self.listen()
      } else {
        self.ready = false
        self.status = String(describing: err)
      }
    }
  }
  func route() -> String? {
    guard ready, let p = connection.currentPath, p.status == .satisfied, p.usesInterfaceType(.wifi),
      !p.usesInterfaceType(.other),
      p.availableInterfaces.contains(where: { $0.type == .wifi && $0.name == iface })
    else { return nil }
    return iface + " Wi-Fi"
  }
  func tick(_ name: String) {
    iface = name
    let t = clock()
    for r in ledger.tick(t, c.timeout) { emit(r) }
    if next == 0 { next = t }
    guard t >= next else { return }
    k += 1
    var r = Row(
      kind: "probe", t: t, source: "UDP", interfaceID: name, segment: segment, target: target,
      seq: k, sent: t, scheduled: next, path: route())
    repeat { next += Double(c.period) } while next <= t
    guard r.path != nil else {
      r.result = "invalid"
      r.reason = "Unverified route • " + status
      r.sent = nil
      emit(r)
      return
    }
    ledger.pending[k] = r
    let key = k
    connection.send(
      content: ledger.packet(c.id, r),
      completion: .contentProcessed { [weak self] error in
        if let error, let self, var bad = self.ledger.pending.removeValue(forKey: key) {
          bad.result = "invalid"
          bad.reason = error.localizedDescription
          self.emit(bad)
        }
      })
  }
  func stop() {
    active = false
    connection.cancel()
    for r in ledger.tick(clock(), c.timeout) { emit(r) }
    for var r in ledger.pending.values {
      r.result = "pending"
      emit(r)
    }
    ledger = Ledger()
  }
}
