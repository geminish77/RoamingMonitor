import Foundation

struct Radio: Codable {
  var bssid: String, alias: String, band: String?, eirp: Double?, source: String?, timestamp: Date?
}
struct Config: Codable {
  static let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.1"
  var schemaVersion = 1, version = Config.appVersion, id = UUID(), start = Date(),
    os = ProcessInfo.processInfo.operatingSystemVersionString
  var device = Host.current().localizedName ?? "Mac", title = "Walk test", site = "", firmware = "",
    inventory = "", vlan = "", auth = "", notes = ""
  var demo = false, interval = 500, host = "", second = "", port = 7070, period = 100,
    timeout = 500, payload = 96
  var rssi = -67.0, snr = 25.0, outage = 150.0, loss = 1.0, window = 5.0, sticky = 10.0
  var monitoring = "Polling",
    capability = "Single association only. FT, MLO links, retry, PER, MCS, NSS unavailable"
  var radios = [Radio]()
}
let iso: ISO8601DateFormatter = {
  let f = ISO8601DateFormatter()
  f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  return f
}()
func fmt(_ x: Double?) -> String { x.map { String(format: "%.1f", $0) } ?? "N/A" }
func mean(_ x: [Double]) -> Double? { x.isEmpty ? nil : x.reduce(0, +) / Double(x.count) }
func pct(_ x: [Double], _ p: Double = 0.95) -> Double? {
  x.isEmpty ? nil : x.sorted()[Int(ceil(Double(x.count) * p)) - 1]
}
struct Row: Codable, Identifiable {
  var id = UUID(), kind: String = "", t: Double = 0, observedAtUtc = iso.string(from: Date()),
    source = "CoreWLAN", reason = ""
  var interfaceID: String?, permission: String?, ssid: String?, bssid: String?, alias: String?,
    ip: String?, band: String?, channel: Int?, width: Int?, phy: String?, security: Int?,
    country: String?
  var rssi: Double?, noise: Double?, tx: Double?, mw: Double?, eirp: Double?, eirpSource: String?,
    eirpAgeSec: Double?
  var callback: Double?, interval: Double?, segment = 0
  var target: String?, seq: Int?, sent: Double?, scheduled: Double?, reply: Double?, rtt: Double?,
    result: String?, path: String?, slidingLoss: Double?
  var oldID: UUID?, newID: UUID?, oldSSID: String?, oldBSSID: String?, oldAlias: String?,
    oldRSSI: Double?, oldSNR: Double?, oldBand: String?, oldChannel: Int?, deltaRSSI: Double?,
    deltaSNR: Double?, transition: Double?, downMS: Double?, ping = false
  var snr: Double? {
    guard let rssi, let noise else { return nil }
    return rssi - noise
  }
  var power: Double? { mw.flatMap { $0 > 0 ? 10 * log10($0) : nil } }
  var valid: Bool { bssid != nil && ssid != nil && reason.isEmpty }
  var isRoam: Bool { kind == "event" && result == "Roam" }
  var eligible: Bool { ["ok", "lost", "late"].contains(result ?? "") }
  var name: String { alias ?? bssid ?? "N/A" }
}
struct Detector {
  var last: Row?, down: Double?, uncertain = false, previous: Row?, weak: Double?, flagged = false,
    state = "", segment = 0
  mutating func accept(_ s: inout Row, _ c: Config) -> Row? {
    let a = last
    var label = ""
    var ping = false
    if (s.interval ?? 0) > Double(c.interval) * 3 {
      uncertain = true
      previous = nil
      weak = nil
      flagged = false
    }
    if !s.valid {
      weak = nil
      flagged = false
      previous = nil
      let known = ["Link down", "Power off"].contains(s.reason)
      if known { down = down ?? s.t } else { uncertain = true }
      if state == s.reason {
        s.segment = segment
        return nil
      }
      state = s.reason
      label = state
    } else {
      state = "Associated"
      if let a {
        if uncertain || a.interfaceID != s.interfaceID {
          label = "Unknown"
        } else if a.ssid != s.ssid {
          label = "Network switch"
        } else if down != nil {
          label = a.bssid == s.bssid ? "Reconnect" : "Reconnect + change"
        } else if a.bssid != s.bssid {
          label = "Roam"
          if let p = previous { ping = p.oldBSSID == s.bssid && s.t - p.t <= c.window * 1000 }
        }
      } else {
        label = "Connected"
      }
      last = s
      if !label.isEmpty || (s.rssi ?? 0) >= c.rssi {
        weak = nil
        flagged = false
      }
      if (s.rssi ?? 0) < c.rssi {
        weak = weak ?? s.t
        if !flagged && s.t - weak! >= c.sticky * 1000 {
          flagged = true
          label = "Sticky?"
        }
      }
    }
    if !label.isEmpty && label != "Sticky?" { segment += 1 }
    s.segment = segment
    guard !label.isEmpty else { return nil }
    var e = s
    e.newID = s.id
    e.id = UUID()
    e.kind = "event"
    e.result = label
    e.ping = ping
    e.oldID = a?.id
    e.oldSSID = a?.ssid
    e.oldBSSID = a?.bssid
    e.oldAlias = a?.alias
    e.oldRSSI = a?.rssi
    e.oldSNR = a?.snr
    e.oldBand = a?.band
    e.oldChannel = a?.channel
    if let a {
      e.transition = s.t - a.t
      if let x = a.rssi, let y = s.rssi { e.deltaRSSI = y - x }
      if let x = a.snr, let y = s.snr { e.deltaSNR = y - x }
    }
    if s.valid {
      if !uncertain, let down { e.downMS = s.t - down }
      down = nil
      uncertain = false
    }
    if label != "Sticky?" { previous = label == "Roam" ? e : nil }
    return e
  }
}
struct Stats: Codable {
  var count = 0, late = 0, loss: Double?, median: Double?, p95: Double?, maxRTT: Double?,
    variation: Double?, maxScheduleError: Double?, maxInterval: Double?
  var outages = [Double](), goodGaps = [Double](), unresolved = false
  init(_ rows: [Row]) {
    let p = rows.sorted { ($0.sent ?? 0) < ($1.sent ?? 0) }
    let x = p.filter { $0.eligible }
    count = x.count
    late = x.filter { $0.result == "late" }.count
    loss = mean(x.map { $0.result == "ok" ? 0 : 100 })
    let r = x.compactMap { $0.rtt }
    median = pct(r, 0.5)
    p95 = pct(r)
    maxRTT = r.max()
    var diffs = [Double]()
    var failed: Double?
    var good: Double?
    var prior: Row?
    for v in p {
      if prior?.segment != v.segment || !v.eligible {
        if failed != nil { unresolved = true }
        failed = nil
        good = nil
        prior = nil
      }
      guard v.eligible, let sent = v.sent else { continue }
      if let scheduled = v.scheduled {
        maxScheduleError = max(maxScheduleError ?? 0, abs(sent - scheduled))
      }
      if let old = prior?.sent { maxInterval = max(maxInterval ?? 0, sent - old) }
      if let t = v.reply, let rt = v.rtt {
        if let prev = prior?.rtt { diffs.append(abs(rt - prev)) }
        if let f = failed {
          outages.append(t - f)
          if let good { goodGaps.append(t - good) }
          failed = nil
        }
        good = max(good ?? t, t)
      } else {
        failed = failed ?? v.scheduled ?? sent
      }
      prior = v
    }
    unresolved = unresolved || failed != nil
    variation = mean(diffs)
  }
}
struct Review: Codable {
  var before: Stats, after: Stats, preRSSI: Double?, postRSSI: Double?, preSNR: Double?,
    postSNR: Double?, verdict = "N/A", outage: Double?
  init(_ e: Row, _ rows: [Row], _ c: Config) {
    let w = rows.filter { abs(($0.sent ?? $0.t) - e.t) <= 5000 }
    let p = w.filter { $0.kind == "probe" && $0.target == c.host }
    before = Stats(p.filter { ($0.sent ?? 0) < e.t })
    after = Stats(p.filter { ($0.sent ?? 0) >= e.t })
    let a = w.filter { $0.kind == "sample" && $0.valid && $0.t < e.t }
    let b = w.filter { $0.kind == "sample" && $0.valid && $0.t >= e.t }
    preRSSI = mean(a.compactMap { $0.rssi })
    postRSSI = mean(b.compactMap { $0.rssi })
    preSNR = mean(a.compactMap { $0.snr })
    postSNR = mean(b.compactMap { $0.snr })
    let all = Stats(p)
    outage = all.outages.max()
    guard e.result == "Roam", let r = e.rssi, let n = e.snr, !c.host.isEmpty else { return }
    verdict = "Insufficient"
    guard min(before.count, after.count) >= 4000 / c.period, (before.loss ?? 100) <= c.loss,
      (before.p95 ?? .infinity) <= c.outage, !all.unresolved,
      max(Double(c.period), all.maxInterval ?? 0) <= c.outage,
      !w.contains(where: { ["Pause", "Sleep"].contains($0.result ?? "") }),
      !b.isEmpty, !a.isEmpty, !w.contains(where: { $0.kind == "sample" && !$0.valid }),
      p.allSatisfy({ $0.eligible }), let l = after.loss
    else { return }
    verdict =
      r >= c.rssi && n >= c.snr && l <= c.loss && (outage ?? 0) <= c.outage ? "PASS" : "FAIL"
  }
}
struct Summary: Codable {
  var pings = [String: Stats]()
  var rfCoveragePercent: Double?, samples: Int, validPercent: Double?, averageInterval: Double?,
    maxInterval: Double?, counts: [String: Int], pingPercent: Double?, probes = [String: Stats](),
    reviews = [String: Review]()
  init(_ rows: [Row], _ c: Config) {
    let s = rows.filter { $0.kind == "sample" }
    let e = rows.filter { $0.kind == "event" }
    rfCoveragePercent = mean(s.map { $0.rssi != nil ? 100 : 0 })
    samples = s.count
    validPercent = mean(s.map { $0.valid ? 100 : 0 })
    averageInterval = mean(s.compactMap { $0.interval })
    maxInterval = s.compactMap { $0.interval }.max()
    counts = Dictionary(grouping: e, by: { $0.result ?? "" }).mapValues { $0.count }
    let roam = e.filter { $0.result == "Roam" }
    pingPercent = mean(roam.map { $0.ping ? 100 : 0 })
    for event in roam { reviews[event.id.uuidString] = Review(event, rows, c) }
    for (target, p) in Dictionary(
      grouping: rows.filter { $0.kind == "probe" }, by: { $0.target ?? "" })
    { probes[target] = Stats(p) }
    for (key, group) in Dictionary(
      grouping: rows.filter { $0.kind == "ping" }, by: { $0.source + " " + ($0.target ?? "N/A") })
    { pings[key] = Stats(group) }
  }
}

// Persist only the prompt attempt. Authorization always comes from Core Location.
enum LocationPrompt {
  static func takeIfNeeded(undecided: Bool, defaults: UserDefaults = .standard) -> Bool {
    let key = "didRequestLocation"
    guard undecided, !defaults.bool(forKey: key) else { return false }
    defaults.set(true, forKey: key)
    return true
  }
}
