import AppKit
import CoreLocation
import Foundation

func nowMS() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }
// Mutable session state is confined to q. Radio reads are serialized on rf.
final class Session: @unchecked Sendable {
  let q = DispatchQueue(label: "session"), rf = DispatchQueue(label: "radio"), wifi = WLAN()
  var c: Config, archive: Archive?, timer: DispatchSourceTimer?, radioTimer: DispatchSourceTimer?,
    echo = [Echo]()
  var detector = Detector(), origin = 0.0, last: Double?, iface = "", generation = 0, paused = true,
    stopped = false, index = 0, permission = "Unknown"
  var pingTargets = Set<PingTarget>()
  var pingTickets = [PingTarget: UUID]()
  var pingNext = [PingTarget: Double]()
  var pingRuns = [PingTarget: Int]()
  var pingSequence = [PingTarget: Int]()
  func selectPings(_ targets: Set<PingTarget>) {
    for removed in pingTargets.subtracting(targets) {
      pingTickets[removed] = nil
      pingNext[removed] = nil
    }
    for added in targets.subtracting(pingTargets) { pingRuns[added, default: 0] += 1 }
    pingTargets = targets
  }
  func tickPings() {
    guard !paused, !stopped else { return }
    for target in pingTargets {
      let t = time()
      guard t >= (pingNext[target] ?? 0), pingTickets[target] == nil else { continue }
      pingNext[target] = (pingNext[target] ?? t) + 1000
      if pingNext[target]! <= t { pingNext[target] = t + 1000 }
      pingSequence[target, default: 0] += 1
      let seq = pingSequence[target]!
      let name = iface
      let base = origin
      let g = pingRuns[target, default: 0]
      if c.demo {
        let local = target == .gateway
        let lost = (index % 400) / 10 == 9
        let ms = Double((local ? 2 : 14) + seq % 5)
        save(
          Row(
            kind: "ping", t: t, source: target.rawValue, interfaceID: "DEMO", segment: g,
            target: local ? "192.0.2.1" : PingTarget.publicIP, seq: seq,
            sent: max(0, t - (lost ? 900 : ms)), reply: lost ? nil : t,
            rtt: lost ? nil : ms, result: lost ? "lost" : "ok", path: "DEMO"))
        continue
      }
      let ticket = UUID()
      pingTickets[target] = ticket
      DispatchQueue.global(qos: .utility).async { [weak self] in
        let row = target.measure(name, seq, g, base)
        guard let self else { return }
        self.q.async {
          guard self.pingTickets[target] == ticket else { return }
          self.pingTickets[target] = nil
          guard self.iface == name, !self.paused, !self.stopped else { return }
          self.save(row)
        }
      }
    }
  }
  var pendingDemo = [Row]()
  var buffer = [Row](), recent = [Row](), flushAt = 0.0
  let output: ([Row], String, URL?, String) -> Void
  init(_ config: Config, _ output: @escaping ([Row], String, URL?, String) -> Void) {
    c = config
    self.output = output
  }
  func start() {
    q.async { [self] in
      c.start = Date()
      c.monitoring = c.demo ? "DEMO" : wifi.monitor()
      do { archive = try Archive(home, c) } catch {
        output([], "", nil, error.localizedDescription)
        return
      }
      origin = nowMS()
      resume("Start")
    }
  }
  func time() -> Double { nowMS() - origin }
  func save(_ r: Row) {
    guard !stopped else { return }
    do {
      try archive?.append(r)
      buffer.append(r)
    } catch {
      stopped = true
      timer?.cancel()
      radioTimer?.cancel()
      echo.forEach { $0.stop() }
      wifi.end()
      output([], c.monitoring, nil, error.localizedDescription)
    }
  }
  func flush() {
    output(buffer, c.monitoring, archive?.folder, "")
    buffer = []
    flushAt = time() + 250
  }
  func mark(_ label: String) {
    save(Row(kind: "event", t: time(), source: c.demo ? "DEMO" : "System", result: label))
    flush()
  }
  func probe(_ row: Row) {
    var r = row
    r.observedAtUtc = iso.string(from: Date())
    recent.removeAll { $0.t < r.t - 5000 || $0.id == r.id }
    recent.append(r)
    r.slidingLoss = mean(
      recent.filter { $0.target == r.target && $0.eligible }.map { $0.result == "ok" ? 0 : 100 })
    save(r)
  }
  func sample(_ row: Row) {
    var s = row
    s.observedAtUtc = iso.string(from: Date())
    if !c.demo {
      s.permission = permission
      if s.reason == "ID unavailable" && permission != "Authorized" {
        s.reason = "Location • " + permission
      }
    }
    iface = s.interfaceID ?? ""
    s.interval = last.map { s.t - $0 }
    last = s.t
    let e = detector.accept(&s, c)
    save(s)
    if let e { save(e) }
  }
  func resume(_ label: String) {
    guard paused && !stopped else { return }
    paused = false
    generation += 1
    let g = generation
    mark(label)
    let config = c
    if !c.demo {
      for h in Set([c.host, c.second]) where !h.isEmpty {
        echo.append(
          Echo(c, h, q, g, { [weak self] in self?.time() ?? 0 }, { [weak self] in self?.probe($0) })
        )
      }
      let collect: (String, Double?) -> Void = { [weak self] src, cb in
        guard let self else { return }
        var r = self.wifi.read(config)
        if r.reason == "Inconsistent" || r.reason == "ID unavailable" {
          let check = self.wifi.read(config)
          if check.valid && r.reason != "Inconsistent" { r = check }
        }
        r.source = src
        r.callback = cb
        r.t = self.time()
        let snapshot = r
        self.q.async { if g == self.generation { self.sample(snapshot) } }
      }
      wifi.notify = { [weak self] src in
        let cb = self?.time()
        self?.rf.async { collect(src, cb) }
      }
      let rt = DispatchSource.makeTimerSource(queue: rf)
      rt.schedule(deadline: .now(), repeating: .milliseconds(c.interval))
      rt.setEventHandler { collect("CoreWLAN", nil) }
      rt.resume()
      radioTimer = rt
    }
    let t = DispatchSource.makeTimerSource(queue: q)
    t.schedule(deadline: .now(), repeating: .milliseconds(c.demo ? 100 : echo.isEmpty ? 250 : 10))
    t.setEventHandler { [weak self] in
      guard let self, g == self.generation else { return }
      if self.c.demo {
        let k = self.index % 400
        if k % 5 == 0 {
          var r = Demo.sample(k / 5)
          r.t = self.time()
          self.sample(r)
        }
        var p = Demo.probe(k)
        let delta = self.time() - p.sent!
        p.t += delta
        p.sent = p.sent! + delta
        p.scheduled = p.sent
        p.reply = p.reply.map { $0 + delta }
        p.seq = self.index
        p.segment = g
        self.pendingDemo.append(p)
        let now = self.time()
        for row in self.pendingDemo where row.t <= now { self.probe(row) }
        self.pendingDemo.removeAll { $0.t <= now }
        self.index += 1
      } else {
        self.echo.forEach { $0.tick(self.iface) }
      }
      if self.last != nil { self.tickPings() }
      if self.time() >= self.flushAt { self.flush() }
    }
    t.resume()
    timer = t
  }
  func pause(_ label: String) {
    guard !stopped else { return }
    generation += 1
    paused = true
    pingTickets.removeAll()
    pingNext.removeAll()
    for target in pingTargets { pingRuns[target, default: 0] += 1 }
    timer?.cancel()
    radioTimer?.cancel()
    for var p in pendingDemo {
      p.t = time()
      p.reply = nil
      p.rtt = nil
      p.result = "pending"
      probe(p)
    }
    pendingDemo = []
    echo.forEach { $0.stop() }
    echo = []
    recent = []
    last = nil
    detector = Detector(segment: detector.segment + 1)
    mark(label)
    if label == "Stop" {
      stopped = true
      if !c.demo { wifi.end() }
      try? archive?.file.close()
    }
  }
}
