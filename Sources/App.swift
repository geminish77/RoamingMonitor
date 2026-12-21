import Charts
import CoreLocation
import SwiftUI
import UniformTypeIdentifiers

func choose(_ folder: Bool = true, _ root: URL? = nil) -> URL? {
  let p = NSOpenPanel()
  p.canChooseDirectories = folder
  p.canChooseFiles = !folder
  p.directoryURL = root
  p.canCreateDirectories = true
  return p.runModal() == .OK ? p.url : nil
}
@MainActor final class Model: NSObject, ObservableObject, CLLocationManagerDelegate {
  @Published var pingTargets = Set<PingTarget>() {
    didSet {
      let targets = pingTargets
      if let s = session { s.q.async { s.selectPings(targets) } }
    }
  }
  @Published var config = Config()
  @Published var rows = [Row]()
  @Published var paused = false
  @Published var running = false
  @Published var replay = false
  @Published var busy = false
  @Published var message = ""
  @Published var folder: URL?
  @Published var mode = "Polling"
  @Published var permission = "Unknown"
  @Published var summary: Summary?
  @Published var roamCount = 0
  var session: Session?, sleeping = false, token = UUID()
  let location = CLLocationManager()
  override init() {
    super.init()
    location.delegate = self
    updatePermission()
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
    center.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
  }
  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    Task { @MainActor in self.updatePermission() }
  }
  func checkLocation(manual: Bool = false) {
    updatePermission()
    let undecided = location.authorizationStatus == .notDetermined
    let firstRequest = LocationPrompt.takeIfNeeded(undecided: undecided)
    if undecided && (firstRequest || manual) {
      location.requestWhenInUseAuthorization()
    } else if manual {
      NSWorkspace.shared.open(URL(string:
        "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
    }
  }
  func updatePermission() {
    switch location.authorizationStatus {
    case .notDetermined: permission = "Not requested"
    case .denied: permission = "Denied"
    case .restricted: permission = "Restricted"
    default: permission = "Authorized"
    }
    let p = permission
    if let s = session { s.q.async { s.permission = p } }
  }
  @objc func sleep() {
    if running && !paused {
      sleeping = true
      toggle("Sleep")
    }
  }
  @objc func wake() {
    if sleeping && running && paused { toggle("Wake") }
    sleeping = false
  }
  func start(_ cfg: Config) {
    config = cfg
    config.id = UUID()
    config.start = Date()
    if cfg.demo {
      config.host = "fixture"
      config.second = ""
      config.interval = 500
      config.period = 100
      config.timeout = 500
      config.radios = []
    }
    token = UUID()
    let id = token
    roamCount = 0
    rows = []
    folder = nil
    summary = nil
    running = true
    paused = false
    replay = false
    let s = Session(config) { [weak self] batch, mode, url, error in
      DispatchQueue.main.async {
        guard let self, self.token == id else { return }
        if !error.isEmpty {
          self.message = error
          self.running = false
          return
        }
        self.mode = mode
        self.folder = url
        self.roamCount += batch.filter { $0.kind == "event" && $0.result == "Roam" }.count
        var list = self.rows
        for r in batch {
          if r.result == "late", let j = list.lastIndex(where: { $0.id == r.id }) {
            list[j] = r
          } else {
            list.append(r)
          }
        }
        if list.count > 16000 { list.removeFirst(2000) }
        self.rows = list
      }
    }
    s.selectPings(pingTargets)
    session = s
    updatePermission()
    s.start()
  }
  func toggle(_ reason: String? = nil) {
    guard let s = session else { return }
    paused.toggle()
    let pause = paused
    s.q.async { if pause { s.pause(reason ?? "Pause") } else { s.resume(reason ?? "Resume") } }
  }
  func stop() {
    guard let s = session else { return }
    busy = true
    running = false
    paused = false
    session = nil
    pingTargets = []
    s.q.async {
      s.pause("Stop")
      let dir = s.archive?.folder
      DispatchQueue.main.async { if let dir { self.load(dir) } else { self.busy = false } }
    }
  }
  func load(_ dir: URL) {
    busy = true
    token = UUID()
    DispatchQueue.global().async {
      do {
        let (c, r) = try Archive.read(dir)
        let stats = Summary(r, c)
        DispatchQueue.main.async {
          self.rows = r
          self.config = c
          self.folder = dir
          self.mode = c.monitoring
          self.roamCount = stats.counts["Roam"] ?? 0
          self.summary = stats
          self.busy = false
          self.replay = true
        }
      } catch {
        DispatchQueue.main.async {
          self.message = error.localizedDescription
          self.busy = false
        }
      }
    }
  }
  func export(privateCopy: Bool = false, zip: Bool = false) {
    guard let folder, let root = choose() else { return }
    busy = true
    DispatchQueue.global().async {
      do {
        let url = try Archive.export(folder, root, privateCopy: privateCopy, zip: zip)
        DispatchQueue.main.async {
          self.busy = false
          NSWorkspace.shared.activateFileViewerSelecting([url])
        }
      } catch {
        DispatchQueue.main.async {
          self.busy = false
          self.message = error.localizedDescription
        }
      }
    }
  }
}
struct Setup: View {
  @ObservedObject var m: Model
  @LocalState var c: Config
  @Environment(\.dismiss) var dismiss
  @LocalState var error = ""
  var body: some View {
    VStack {
      HStack {
        Text("New session").font(.title2.bold())
        Spacer()
        Toggle("DEMO", isOn: $c.demo).toggleStyle(.switch)
      }
      Form {
        Section("Session") {
          TextField("Test", text: $c.title)
          TextField("Site / SSID", text: $c.site)
          TextField("Firmware / DRT", text: $c.firmware)
          TextField("VLAN", text: $c.vlan)
          TextField("Auth", text: $c.auth)
          TextField("Direction / notes", text: $c.notes)
          TextField("Inventory version", text: $c.inventory)
          HStack {
            Button("Load AP JSON") {
              if let url = choose(false) {
                do {
                  c.radios = try decode([Radio].self, Data(contentsOf: url))
                  error = ""
                } catch { self.error = error.localizedDescription }
              }
            }
            Text("\(c.radios.count) radios")
            Button("Clear") { c.radios = [] }
          }
          Picker("RF interval (ms)", selection: $c.interval) {
            ForEach([250, 500, 1000], id: \.self) { Text(String($0)) }
          }.pickerStyle(.segmented)
        }
        Section("UDP echo • 허가된 대상만 입력하세요. 비우면 RF only") {
          TextField("Primary", text: $c.host)
          TextField("Secondary", text: $c.second)
          TextField("Port", value: $c.port, format: .number.grouping(.never))
          Picker("Interval (ms)", selection: $c.period) {
            ForEach([50, 100, 200, 500], id: \.self) { Text(String($0)) }
          }.pickerStyle(.segmented)
          Stepper("Timeout  \(c.timeout) ms", value: $c.timeout, in: 50...5000, step: 50)
        }.disabled(c.demo)
        Section("KPI • 예시 기준") {
          HStack {
            Button("Voice") {
              c.rssi = -67
              c.snr = 25
              c.outage = 150
              c.loss = 1
            }
            Button("Data") {
              c.rssi = -70
              c.snr = 20
              c.outage = 500
              c.loss = 1
            }
          }
          TextField("RSSI (dBm)", value: $c.rssi, format: .number)
          TextField("SNR (dB)", value: $c.snr, format: .number)
          TextField("Outage (ms)", value: $c.outage, format: .number)
          TextField("Loss (%)", value: $c.loss, format: .number)
          Stepper("Ping-pong  \(Int(c.window)) s", value: $c.window, in: 3...10)
          Stepper("Sticky  \(Int(c.sticky)) s", value: $c.sticky, in: 1...120)
        }
      }.formStyle(.grouped)
      Text(error).foregroundStyle(.red)
      HStack {
        Button("Cancel") { dismiss() }
        Spacer()
        Button(c.demo ? "Start DEMO" : "Start measurement") {
          m.start(c)
          dismiss()
        }.keyboardShortcut(.defaultAction).disabled(
          !c.demo
            && (!(1...65535).contains(c.port) || c.host == "fixture" || c.outage <= 0
              || !(0...100).contains(c.loss))
        )
      }
    }.padding().frame(width: 530, height: 660)
  }
}
enum Metric: String, CaseIterable {
  case rssi = "RSSI · dBm"
  case snr = "SNR · dB"
  case noise = "Noise · dBm"
  case rate = "Tx PHY · Mbps"
  case power = "Client Tx · dBm"
  case rtt = "RTT · ms"
  case loss = "Loss 5s · %"
  case eirp = "AP EIRP · dBm"
  func get(_ r: Row) -> Double? {
    switch self {
    case .rssi: return r.rssi
    case .snr: return r.snr
    case .noise: return r.noise
    case .rate: return r.tx
    case .power: return r.power
    case .rtt: return r.rtt
    case .loss: return r.slidingLoss
    case .eirp: return r.eirp
    }
  }
}
let colors: [Color] = [.teal, .indigo, .orange, .pink, .blue, .purple]
func colorID(_ s: String) -> Int { s.utf8.reduce(0) { ($0 * 31 + Int($1)) % colors.count } }
struct Point: Identifiable {
  let id: UUID, x: Double, y: Double, label: String, group: String
}
func detail(_ e: Row) -> String {
  "\(e.result ?? "") \(e.ping ? "↩ Ping-pong":"")  \(e.oldBSSID ?? "—") → \(e.bssid ?? "—")   Δ \(fmt(e.deltaRSSI)) dB"
}
struct Plot: View {
  let rows: [Row], events: [Row], metric: Metric, lo: Double, hi: Double
  @LocalState var tip = ""
  var points: [Point] {
    var out = [Point]()
    var gap = [String: Int]()
    let udp = metric == .rtt || metric == .loss
    for r in rows where r.t >= lo && r.t <= hi && r.kind == (udp ? "probe" : "sample") {
      let key = r.target ?? r.bssid ?? "?"
      guard udp ? r.eligible : r.valid, let y = metric.get(r) else {
        gap[key, default: 0] += 1
        continue
      }
      out.append(
        Point(
          id: r.id, x: r.t / 1000, y: y, label: key,
          group: "\(key)-\(r.segment)-\(gap[key,default:0])"))
    }
    guard out.count > 2500 else { return out }
    // Keep bucket extrema so short signal dips remain visible at full scale.
    let strideSize = max(2, out.count / 1000)
    var compact = [Point]()
    for i in stride(from: 0, to: out.count, by: strideSize) {
      let bucket = out[i..<min(i + strideSize, out.count)]
      if bucket.first?.group != bucket.last?.group {
        compact.append(contentsOf: bucket)
        continue
      }
      let low = bucket.min { $0.y < $1.y }!
      let high = bucket.max { $0.y < $1.y }!
      compact.append(contentsOf: low.id == high.id ? [low] : [low, high].sorted { $0.x < $1.x })
    }
    return compact
  }
  var body: some View {
    let p = points
    let markers = events.filter { $0.t >= lo && $0.t <= hi }
    VStack(alignment: .leading) {
      HStack {
        ForEach(Set(p.map { $0.label }).sorted(), id: \.self) { key in
          Text((colorID(key) % 2 == 0 ? "━━ " : "┅ ") + key).foregroundStyle(colors[colorID(key)])
        }
        Spacer()
        Text("Elapsed · s").foregroundStyle(.secondary)
      }.font(.caption.monospaced())
      Chart {
        ForEach(p) { v in
          LineMark(x: .value("s", v.x), y: .value("Value", v.y), series: .value("Series", v.group))
            .foregroundStyle(colors[colorID(v.label)]).lineStyle(
              StrokeStyle(lineWidth: 2, dash: colorID(v.label) % 2 == 0 ? [] : [6, 3]))
          PointMark(x: .value("s", v.x), y: .value("Value", v.y)).symbolSize(p.count < 400 ? 10 : 1)
            .foregroundStyle(colors[colorID(v.label)])
        }
        ForEach(markers) { e in
          RuleMark(x: .value("s", e.t / 1000)).foregroundStyle(
            e.result == "Roam" ? Color.orange : Color.secondary.opacity(0.5)
          )
          .annotation(position: .top) {
            Text(e.result == "Roam" ? "◆" : "·").foregroundStyle(.orange)
          }
        }
      }.chartXScale(domain: lo / 1000...hi / 1000)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartOverlay { proxy in
          GeometryReader { geo in
            Rectangle().fill(.clear).contentShape(Rectangle()).onContinuousHover { phase in
              if case .active(let pos) = phase, let f = proxy.plotFrame,
                let x: Double = proxy.value(atX: pos.x - geo[f].minX),
                let e = markers.min(by: { abs($0.t - x * 1000) < abs($1.t - x * 1000) }),
                abs(e.t - x * 1000) < (hi - lo) * 0.03
              {
                tip = detail(e)
              } else {
                tip = ""
              }
            }
          }
        }
        .overlay { if p.isEmpty { Text("N/A  ·  유효한 측정값 없음").foregroundStyle(.secondary) } }
      Text(tip.isEmpty ? markers.last.map(detail) ?? " " : tip).font(.caption.monospaced())
        .lineLimit(1)
    }
  }
}
typealias LocalState<Value> = SwiftUI.State<Value>
