import Foundation

let home = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  .appendingPathComponent("RoamingMonitor")
func encode<T: Encodable>(_ x: T) throws -> Data {
  let e = JSONEncoder()
  e.outputFormatting = [.sortedKeys]
  e.dateEncodingStrategy = .iso8601
  return try e.encode(x)
}
func decode<T: Decodable>(_ t: T.Type, _ d: Data) throws -> T {
  let e = JSONDecoder()
  e.dateDecodingStrategy = .iso8601
  return try e.decode(t, from: d)
}
func csv(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
func fields(_ x: Encodable) throws -> [String: String] {
  let obj = try JSONSerialization.jsonObject(with: encode(x)) as! [String: Any]
  return obj.mapValues { String(describing: $0) }
}
struct Archive {
  var folder: URL, file: FileHandle
  init(_ root: URL, _ c: Config) throws {
    folder = root.appendingPathComponent(c.id.uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try encode(c).write(
      to: folder.appendingPathComponent("session.json"), options: .withoutOverwriting)
    let url = folder.appendingPathComponent("raw.ndjson")
    try Data().write(to: url)
    file = try FileHandle(forWritingTo: url)
  }
  func append(_ row: Row) throws { try file.write(contentsOf: encode(row) + Data([10])) }
  static func read(_ dir: URL) throws -> (Config, [Row]) {
    let c = try decode(Config.self, Data(contentsOf: dir.appendingPathComponent("session.json")))
    var list = [Row]()
    var seen = [UUID: Int]()
    for line in try Data(contentsOf: dir.appendingPathComponent("raw.ndjson")).split(separator: 10)
    {
      let r = try decode(Row.self, line)
      if let i = seen[r.id] {
        list[i] = r
      } else {
        seen[r.id] = list.count
        list.append(r)
      }
    }
    return (c, list.sorted { $0.t < $1.t })
  }
  static func export(_ dir: URL, _ root: URL, privateCopy: Bool = false, zip: Bool = false) throws
    -> URL
  {
    var (c, rows) = try read(dir)
    if privateCopy {
      var ids = [String: String]()
      func mask(_ value: String?, _ prefix: String) -> String? {
        guard let value else { return nil }
        let key = prefix + value
        if ids[key] == nil { ids[key] = prefix + String(ids.count + 1) }
        return ids[key]
      }
      c.device = "Mac"
      c.title = "Redacted"
      c.site = ""
      c.notes = ""
      c.auth = ""
      c.firmware = ""
      c.inventory = ""
      c.vlan = ""
      c.radios = []
      if !c.host.isEmpty { c.host = mask(c.host, "Host-")! }
      if !c.second.isEmpty { c.second = mask(c.second, "Host-")! }
      for i in rows.indices {
        var r = rows[i]
        r.ssid = mask(r.ssid, "SSID-")
        r.oldSSID = mask(r.oldSSID, "SSID-")
        r.bssid = mask(r.bssid, "Radio-")
        r.oldBSSID = mask(r.oldBSSID, "Radio-")
        r.target = mask(r.target, "Host-")
        r.ip = nil
        r.alias = nil
        r.oldAlias = nil
        if r.eirpSource != nil { r.eirpSource = "External" }
        if r.kind == "probe" && !r.reason.isEmpty { r.reason = "Unavailable" }
        rows[i] = r
      }
    }
    let out = root.appendingPathComponent(
      (c.demo ? "DEMO-" : "Walk-") + String(UUID().uuidString.prefix(8)))
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: false)
    try encode(c).write(to: out.appendingPathComponent("session.json"))
    let raw = out.appendingPathComponent("raw.ndjson")
    if privateCopy {
      try Data().write(to: raw)
      let stream = try FileHandle(forWritingTo: raw)
      for r in rows { try stream.write(contentsOf: encode(r) + Data([10])) }
      try stream.close()
    } else {
      try FileManager.default.copyItem(at: dir.appendingPathComponent("raw.ndjson"), to: raw)
    }
    let summary = Summary(rows, c)
    try encode(summary).write(to: out.appendingPathComponent("summary.json"))
    for kind in ["sample", "event", "probe", "ping"] {
      let items = rows.filter { $0.kind == kind }
      var keys = [
        "id", "observedAtUtc", "monotonic_elapsed_ms", "source", "reason", "interfaceID", "ssid",
        "bssid", "rssi", "noise", "snr", "tx", "mw", "client_dBm", "eirp",
        "sample_interval_actual_ms", "result",
      ]
      if kind == "event" { keys.removeAll { $0 == "source" } }
      var lines = [[String: String]]()
      for r in items {
        var d = try fields(r)
        if kind == "event" { d["source"] = nil }
        d["monotonic_elapsed_ms"] = d.removeValue(forKey: "t")
        d["sample_interval_actual_ms"] = d.removeValue(forKey: "interval")
        d["snr"] = r.snr.map { String($0) }
        d["client_dBm"] = r.power.map { String($0) }
        if let v = summary.reviews[r.id.uuidString] {
          d["verdict"] = v.verdict
          d["outage_ms"] = v.outage.map { String($0) }
          d["postLoss"] = v.after.loss.map { String($0) }
        }
        for k in d.keys.sorted() where !keys.contains(k) { keys.append(k) }
        lines.append(d)
      }
      let body =
        ([keys.joined(separator: ",")]
        + lines.map { d in keys.map { csv(d[$0] ?? "") }.joined(separator: ",") }).joined(
          separator: "\r\n")
      try body.write(
        to: out.appendingPathComponent(kind + "s.csv"), atomically: true, encoding: .utf8)
    }
    if zip {
      let proc = Process()
      let destination = out.appendingPathExtension("zip")
      proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
      proc.arguments = ["-c", "-k", "--keepParent", out.path, destination.path]
      try proc.run()
      proc.waitUntilExit()
      guard proc.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
      return destination
    }
    return out
  }
}
struct Demo {
  static func sample(_ i: Int) -> Row {
    let b = (18..<26).contains(i) || i >= 52
    var s = Row(
      kind: "sample", t: Double(i * 500), source: "DEMO", interfaceID: "fixture",
      permission: "DEMO", ssid: "Lab", bssid: b ? "02:00:00:00:00:02" : "02:00:00:00:00:01",
      band: b ? "6" : "5", channel: b ? 37 : 36, width: 80, phy: "ax")
    s.rssi = b ? -58 : -52 - Double(i % 18)
    s.noise = -92
    s.tx = b ? 960 : 480
    s.mw = 20
    if i == 17 { s.rssi = -70 }
    if i == 39 || i == 40 { s = Row(kind: "sample", t: s.t, source: "DEMO", reason: "Link down") }
    return s
  }
  static func probe(_ k: Int) -> Row {
    let t = Double(k * 100)
    let lost = k == 90 || k == 91
    let rt = Double(4 + k % 7)
    return Row(
      kind: "probe", t: t + (lost ? 500 : rt), source: "DEMO", target: "fixture", seq: k, sent: t,
      scheduled: t, reply: lost ? nil : t + rt, rtt: lost ? nil : rt, result: lost ? "lost" : "ok",
      path: "DEMO")
  }
}
