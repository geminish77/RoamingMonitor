import Foundation

var c = Config()
c.demo = true
c.host = "fixture"
c.device = "Fixture Mac"
c.monitoring = "DEMO"
c.title = "Lab, \"A to B\""
c.start = Date(timeIntervalSince1970: 1_767_225_600)
let a = Demo.sample(17)
let b = Demo.sample(18)
let down = Demo.sample(39)
func run(_ samples: [Row]) -> [Row] {
  var d = Detector()
  var out = [Row]()
  for var s in samples { if let e = d.accept(&s, c) { out.append(e) } }
  return out
}
let pair = run([a, b, b])
assert(pair.count == 2 && pair.first?.result == "Connected" && pair.last?.deltaRSSI == 12)
assert(run([a, down, b]).last?.result == "Reconnect + change")
assert(run([a, down, a]).last?.result == "Reconnect")
var guest = b
guest.ssid = "Guest"
assert(run([a, guest]).last?.result == "Network switch")
var denied = down
denied.reason = "Denied"
assert(run([a, denied, b]).last?.result == "Unknown")
var back = a
back.t = 10000
back.observedAtUtc = "2001-01-01T00:00:00Z"
assert(run([a, b, back]).last?.ping == true)
var l = Ledger()
for k in 1...3 { l.pending[k] = Row(kind: "probe", t: 0, seq: k, sent: Double(k * 100)) }
let data = (1...3).map { l.packet(c.id, l.pending[$0]!) }
assert(l.receive(Data(), c, 330) == nil)
let r3 = l.receive(data[2], c, 340)!
assert(l.receive(data[2], c, 341) == nil)
let r1 = l.receive(data[0], c, 350)!
assert(l.tick(710, 500).count == 1)
let r2 = l.receive(data[1], c, 800)!
let stats = Stats([r3, r1, r2])
assert(
  stats.count == 3 && stats.late == 1 && stats.p95 == 250 && stats.variation == nil
    && stats.outages == [140])
var interrupted = r3
interrupted.segment = 1
assert(Stats([r1, r2, interrupted]).outages.isEmpty)
print("PASS detector, clock, loss, reorder, duplicate, late, segment boundary")
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let store = try Archive(root, c)
var d = Detector()
func save(_ r: Row) throws {
  var x = r
  x.observedAtUtc = iso.string(from: c.start.addingTimeInterval(r.t / 1000))
  try store.append(x)
}
for i in 0..<400 {
  if i % 5 == 0 {
    var s = Demo.sample(i / 5)
    if i > 0 { s.interval = 500 }
    let e = d.accept(&s, c)
    try save(s)
    if let e { try save(e) }
  }
  try save(Demo.probe(i))
}
try store.file.close()
let (_, rows) = try Archive.read(store.folder)
let output = try Archive.export(store.folder, URL(fileURLWithPath: CommandLine.arguments[1]))
let (cfg, replay) = try Archive.read(output)
let summary = Summary(replay, cfg)
let lhs = try encode(summary)
let rhs = try encode(Summary(rows, c))
assert(lhs == rhs && summary.counts["Roam"] == 3 && summary.probes["fixture"]?.loss == 0.5)
assert(replay.contains { $0.kind == "sample" && $0.rssi == nil })
print("PASS export + replay", output.path)
let zip = try Archive.export(store.folder, root, privateCopy: true, zip: true)
let (masked, privateRows) = try Archive.read(zip.deletingPathExtension())
assert(
  masked.device == "Mac" && !privateRows.contains { $0.ssid == "Lab" || $0.target == "fixture" })
assert(Summary(privateRows, masked).counts == summary.counts)
print("PASS masked ZIP")
let long = try Archive(root, Config())
for i in 0..<7200 {
  var s = Demo.sample(i % 80)
  s.t = Double(i * 500)
  try long.append(s)
  for j in 0..<5 { try long.append(Demo.probe(i * 5 + j)) }
}
try long.file.close()
let (_, all) = try Archive.read(long.folder)
assert(all.count == 43200 && Summary(all, c).samples == 7200)
print("PASS 7200 samples + 36000 probes")

let session = Session(c) { _, _, _, _ in }
session.paused = false
session.origin = nowMS() - 1000
session.selectPings([.gateway, .external])
session.tickPings()
assert(
  session.buffer.count == 2 && Set(session.buffer.map { $0.source }) == ["Gateway", "External"])
session.selectPings([.external])
session.pingNext = [:]
session.index = 90
session.tickPings()
assert(
  session.buffer.count == 3 && session.buffer.last?.result == "lost"
    && session.buffer.last?.source == "External")
session.pause("Pause")
session.tickPings()
assert(session.buffer.isEmpty)
let pingStore = try Archive(root, Config())
session.paused = false
session.pingNext = [:]
session.selectPings([.gateway, .external])
session.tickPings()
for row in session.buffer { try pingStore.append(row) }
try pingStore.file.close()
let pingDir = try Archive.export(pingStore.folder, root, privateCopy: true)
let (pingConfig, pingRows) = try Archive.read(pingDir)
let pingStats = Summary(pingRows, pingConfig)
assert(pingStats.pings.count == 2 && pingStats.probes.isEmpty)
let csvBody = try String(contentsOf: pingDir.appendingPathComponent("pings.csv"), encoding: .utf8)
assert(csvBody.contains("Gateway") && !csvBody.contains("168.126.63.1"))
print("PASS dual Ping, deselection, pause, loss, redaction, export and replay")

let suite = "test.prompt." + UUID().uuidString
let preferences = UserDefaults(suiteName: suite)!
assert(!LocationPrompt.takeIfNeeded(undecided:false, defaults:preferences))
assert(LocationPrompt.takeIfNeeded(undecided:true, defaults:preferences))
assert(!LocationPrompt.takeIfNeeded(undecided:true, defaults:UserDefaults(suiteName:suite)!))
assert(!LocationPrompt.takeIfNeeded(undecided:false, defaults:preferences))
preferences.removePersistentDomain(forName:suite)
print("PASS location prompt once and existing decisions")

assert(pair.filter(\.isRoam).count == 1)
assert(!run([a,down,b]).contains(where: \.isRoam))
assert(!run([a,guest]).contains(where: \.isRoam))
assert(!run([a,denied,b]).contains(where: \.isRoam))
assert(run([a,b,back]).filter(\.isRoam).count == 2)
print("PASS roaming highlight event selection")

let eventCSV = try String(contentsOf: output.appendingPathComponent("events.csv"), encoding: .utf8)
let eventKeys = eventCSV.prefix(while: { !$0.isNewline }).split(separator: ",")
assert(!eventKeys.contains("source") && eventKeys.contains("result"))
assert(replay.contains { $0.kind == "event" && $0.source == "DEMO" })
print("PASS event CSV without source, raw replay intact")
