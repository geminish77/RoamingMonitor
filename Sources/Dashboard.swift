import CoreLocation
import SwiftUI

func show<T>(_ x: T?) -> String { x.map { String(describing: $0) } ?? "—" }
func link(_ s: Row) -> String {
  "\(show(s.band)) GHz  ·  Ch \(show(s.channel))  ·  \(show(s.width)) MHz"
}
struct Side: View {
  @ObservedObject var m: Model
  let s: Row
  func line(_ name: String, _ text: String) -> some View {
    LabeledContent(name, value: text).font(.callout.monospacedDigit()).textSelection(.enabled)
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 9) {
        Text(m.replay ? "SESSION • LAST SAMPLE" : "CURRENT CONNECTION").font(.caption.bold())
          .foregroundStyle(.secondary)
        Text(s.ssid ?? "N/A").font(.title2.bold())
        Text(s.bssid ?? "BSSID unavailable").font(.body.monospaced())
        if let name = s.alias { Text(name) }
        Text(link(s))
        Divider()
        line("RSSI", fmt(s.rssi) + " dBm")
        line("Noise", fmt(s.noise) + " dBm")
        line("SNR", fmt(s.snr) + " dB")
        line("PHY", show(s.phy) + " · " + fmt(s.tx) + " Mbps")
        line("Client Tx", fmt(s.mw) + " mW / " + fmt(s.power) + " dBm")
        line("AP EIRP", fmt(s.eirp) + " dBm")
        if let src = s.eirpSource { Text(src + " · age " + fmt(s.eirpAgeSec) + " s") }
        line("Security / country", show(s.security) + " / " + show(s.country))
        line(show(s.interfaceID), s.ip ?? "N/A")
        Divider()
        line("Source", s.source)
        line("Location", s.permission ?? m.permission)
        Text(m.mode)
        if !m.config.host.isEmpty {
          let recent = m.rows.suffix(500).filter {
            $0.kind == "probe" && $0.target == m.config.host
          }
          let stats = Stats(Array(recent))
          line("Recent outage", fmt(stats.outages.last) + " ms")
          line("Recent RTT p95", fmt(stats.p95) + " ms")
          if let last = recent.last, !last.reason.isEmpty {
            Text(last.reason).foregroundStyle(.orange)
          }
        }
        Text(s.observedAtUtc).font(.caption.monospaced())
        if !s.reason.isEmpty { Text(s.reason).foregroundStyle(.orange) }
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
          if m.running
            && (m.paused
              || ctx.date.timeIntervalSince(iso.date(from: s.observedAtUtc) ?? .distantPast) > 2)
          {
            Text("STALE").foregroundStyle(.orange)
          }
        }
        Text("Client Tx · OS 보고값 / 미교정").font(.caption).foregroundStyle(.secondary)
        Text("N/A · OS 미제공 또는 유효값 없음").font(.caption).foregroundStyle(.secondary)
      }.padding()
    }
  }
}
struct Log: View {
  @ObservedObject var m: Model
  let events: [Row]
  @Binding var focus: Double?
  @LocalState var tab = 0
  func description(_ e: Row) -> String {
    if e.kind == "probe" {
      return
        "\(show(e.target))  #\(show(e.seq))  \(show(e.result))  RTT \(fmt(e.rtt)) ms   loss \(fmt(e.slidingLoss))%   \(show(e.path))  \(e.reason)"
    }
    var text = detail(e) + "   " + show(e.oldSSID) + " → " + show(e.ssid)
    text += "   RSSI \(fmt(e.oldRSSI)) → \(fmt(e.rssi))   SNR \(fmt(e.oldSNR)) → \(fmt(e.snr))"
    text +=
      "   \(show(e.oldBand))/\(show(e.oldChannel)) → \(show(e.band))/\(show(e.channel))   interval \(fmt(e.transition)) ms   down \(fmt(e.downMS)) ms"
    if let v = m.summary?.reviews[e.id.uuidString] {
      text +=
        "   \(v.verdict)   outage \(fmt(v.outage)) ms   loss \(fmt(v.before.loss)) → \(fmt(v.after.loss))%   p95 \(fmt(v.before.p95)) → \(fmt(v.after.p95)) ms"
    }
    return text
  }
  var body: some View {
    VStack(alignment: .leading) {
      Picker("", selection: $tab) {
        Text("Event log").tag(0)
        Text("Roam summary").tag(1)
        Text("Probe series").tag(2)
        Text("Session details").tag(3)
      }.pickerStyle(.segmented).labelsHidden()
      if tab == 3 {
        ScrollView {
          Text(report).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
      } else {
        let items =
          tab == 2
          ? m.rows.filter { $0.kind == "probe" } : events.filter { tab == 0 || $0.result == "Roam" }
        ScrollView([.vertical, .horizontal]) {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(items.reversed()) { e in
              Button {
                focus = e.t
              } label: {
                HStack {
                  Text(e.observedAtUtc).foregroundStyle(.secondary)
                  Text(description(e))
                }
                .padding(6).contentShape(Rectangle())
              }.buttonStyle(.plain)
              Divider()
            }
          }.font(.caption.monospaced())
        }.overlay { if items.isEmpty { Text("No observations").foregroundStyle(.secondary) } }
      }
    }.frame(maxHeight: .infinity)
  }
  var report: String {
    let c = m.config
    var t =
      "\(c.title)  ·  \(c.site)  ·  \(c.device)  ·  \(c.os)\n\(c.notes)  \(c.vlan)  \(c.auth)  \(c.firmware)\nRF \(c.interval) ms   UDP \(c.host) \(c.second)  \(c.period) ms / timeout \(c.timeout) ms\n\(c.capability)"
    if let s = m.summary {
      t +=
        "\nSamples \(s.samples)  valid \(fmt(s.validPercent))%   avg/max \(fmt(s.averageInterval))/\(fmt(s.maxInterval)) ms  ping-pong \(fmt(s.pingPercent))%\n\(s.counts)"
      for (h, p) in s.probes {
        t +=
          "\n\(h)   RTT p50/p95/max \(fmt(p.median))/\(fmt(p.p95))/\(fmt(p.maxRTT)) ms   variation \(fmt(p.variation)) ms   loss \(fmt(p.loss))%   max outage \(fmt(p.outages.max())) ms   late \(p.late)"
      }
    }
    return t
  }
}
struct AssociationBanner: View {
  let sample: Row?
  let lastRoam: Row?
  let count: Int
  let status: String
  let highlight: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var accent: Color { highlight ? .orange : .teal }

  func field(_ title: String, _ value: String, mono: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
      Text(value)
        .font(.system(size: 24, weight: .bold, design: mono ? .monospaced : .default))
        .lineLimit(1).minimumScaleFactor(0.66).truncationMode(.middle)
        .textSelection(.enabled).help(value)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 16) {
        Image(systemName: highlight ? "arrow.left.arrow.right.circle.fill" : "wifi")
          .font(.system(size: 28, weight: .semibold)).foregroundStyle(accent).frame(width: 35)
        field("SSID", sample?.ssid ?? "—").frame(maxWidth: .infinity, alignment: .leading)
        Divider().frame(height: 38)
        field("BSSID", sample?.bssid ?? "—", mono: true).frame(width: 270, alignment: .leading)
        Divider().frame(height: 38)
        field("RSSI", sample?.rssi.map { String(format: "%.0f dBm", $0) } ?? "—")
          .monospacedDigit().frame(width: 118, alignment: .leading)
        field("ROAMS", String(count)).monospacedDigit().frame(minWidth: 64, alignment: .leading)
      }
      HStack(spacing: 12) {
        if let e = lastRoam, highlight {
          Text(e.ping ? "로밍 #\(count) · Ping-pong" : "로밍 #\(count)")
            .fontWeight(.bold).padding(.horizontal, 8).padding(.vertical, 2)
            .background(.orange, in: Capsule()).foregroundStyle(.black)
          Text("\(show(e.oldBSSID))  →  \(show(e.bssid))").font(
            .system(.body, design: .monospaced).bold())
          Text("ΔRSSI " + (e.deltaRSSI.map { String(format: "%+.0f dB", $0) } ?? "N/A")).bold()
          Spacer()
          Text("\(show(e.oldBand)) → \(show(e.band)) GHz")
        } else {
          Text(status).bold().foregroundStyle(.secondary)
          if let s = sample {
            if let alias = s.alias { Text(alias).bold() }
            if s.channel != nil { Text(link(s)) }
            if !s.reason.isEmpty { Text(s.reason).foregroundStyle(.orange) }
          }
          Spacer()
          if let e = lastRoam {
            Text("최근 로밍  \(show(e.oldBSSID)) → \(show(e.bssid))")
              .font(.caption.monospaced()).foregroundStyle(.secondary)
          }
        }
      }.lineLimit(1).minimumScaleFactor(0.8).frame(height: 22)
    }
    .padding(.horizontal, 16).padding(.vertical, 10)
    .background(accent.opacity(highlight ? 0.19 : 0.07), in: RoundedRectangle(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12).strokeBorder(
        accent.opacity(highlight ? 1 : 0.28), lineWidth: highlight ? 3 : 1)
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: highlight)
  }
}

struct Dashboard: View {
  @LocalState private var highlightedID: UUID?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Environment(\.scenePhase) private var phase
  @LocalState var showPing = false
  @StateObject var m = Model()
  @LocalState var setup = false
  @LocalState var draft = Config()
  @LocalState var metric = Metric.rssi
  @LocalState var span = 60
  @LocalState var focus: Double?
  var body: some View {
    let rows = m.rows
    let events = rows.filter { $0.kind == "event" }
    let end = rows.suffix(30).map { $0.t }.max() ?? 0
    let s = rows.last { $0.kind == "sample" }
    let roam = events.last { $0.isRoam }
    let active = m.running && !m.paused && !m.replay && !m.busy
    let highlighted = active && highlightedID != nil && highlightedID == roam?.id
    VStack(spacing: 12) {
      HStack {
        Image(nsImage: NSApplication.shared.applicationIconImage)
          .resizable().scaledToFit().frame(width: 40, height: 40).accessibilityHidden(true)
        Text("Wi-Fi Roaming Monitor").font(.title2.bold())
        Text("v" + Config.appVersion).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        if m.config.demo {
          Text("DEMO · 모의 데이터").bold().padding(6).background(.orange, in: Capsule())
            .foregroundStyle(.black)
        }
        Spacer()
        Text(
          m.busy
            ? "Processing…"
            : m.replay ? "REPLAY" : m.paused ? "PAUSED" : m.running ? "LIVE" : "READY"
        ).foregroundStyle(.teal)
        Text(
          String(
            format: "%02d:%02d:%02d", Int(end) / 3_600_000, Int(end) / 60000 % 60,
            Int(end) / 1000 % 60)
        ).monospacedDigit()
      }
      HStack {
        Button("Start", systemImage: "play.fill") { setup = true }.buttonStyle(.borderedProminent)
          .disabled(m.running)
        Button(m.paused ? "Resume" : "Pause") { m.toggle() }.disabled(!m.running)
        Button("Stop") { m.stop() }.disabled(!m.running)
        Button("Mark", systemImage: "flag") {
          if let s = m.session { s.q.async { s.mark("Mark") } }
        }.disabled(!m.running || m.paused)
        Button("Open") {
          if let url = choose(true, home) {
            m.load(url)
            focus = nil
          }
        }.disabled(m.running)
        Menu("Export") {
          Button("Folder") { m.export() }
          Button("Folder + ZIP") { m.export(zip: true) }
          Button("식별자 가리기 + ZIP") { m.export(privateCopy: true, zip: true) }
        }.fixedSize().disabled(m.running || m.folder == nil)
        Spacer()
        Text(m.permission).foregroundStyle(.secondary)
        if m.permission != "Authorized" {
          Button(m.permission == "Not requested" ? "위치 권한" : "위치 설정") {
            m.checkLocation(manual: true)
          }
        }
      }.disabled(m.busy)
      if m.running || s != nil {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
          let stale =
            active
            && ctx.date.timeIntervalSince(
              s.flatMap { iso.date(from: $0.observedAtUtc) } ?? .distantPast) > 2
          let state =
            m.replay
            ? "마지막 기록"
            : m.paused ? "일시정지 · 마지막 기록" : s == nil ? "연결 확인 중" : stale ? "갱신 지연 · 마지막 기록" : "현재 연결"
          AssociationBanner(
            sample: s, lastRoam: roam, count: m.roamCount, status: state, highlight: highlighted)
        }
      }
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Picker("", selection: $metric) {
              ForEach(Metric.allCases, id: \.self) {
                Text($0.rawValue).disabled($0 == .eirp && !rows.contains { $0.eirp != nil })
              }
            }.labelsHidden().frame(width: 175)
            Spacer()
            Picker("", selection: $span) {
              Text("30s").tag(30)
              Text("60s").tag(60)
              Text("5m").tag(300)
              Text("All").tag(0)
            }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
            Button("Live") { focus = nil }
          }
          let width = span == 0 ? max(end, 1000) : Double(span * 1000)
          let lo = max(0, min(end - width, (focus ?? end) - width / 2))
          Plot(rows: rows, events: events, metric: metric, lo: lo, hi: lo + width)
          Slider(
            value: Binding(get: { min(end, focus ?? end) }, set: { focus = $0 }),
            in: 0...max(end, 1))
          let p = rows.last { $0.kind == "probe" }
          HStack {
            Text("RF · \(m.config.interval) ms").foregroundStyle(.secondary)
            Spacer()
            Text(
              p == nil
                ? (m.pingTargets.isEmpty ? "UDP off" : "ICMP Ping")
                : "\(show(p?.target))  ·  \(show(p?.result))  ·  RTT \(fmt(p?.rtt)) ms   Loss \(fmt(p?.slidingLoss))%"
            )
          }.monospacedDigit()
        }.padding().background(.background, in: RoundedRectangle(cornerRadius: 12))
          .overlay {
            RoundedRectangle(cornerRadius: 12).strokeBorder(
              .orange.opacity(highlighted ? 0.9 : 0), lineWidth: 3
            )
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: highlighted)
            .allowsHitTesting(false)
          }
        VStack(spacing: 8) {
          Picker("Sidebar", selection: $showPing) {
            Text("현재 연결").tag(false)
            Text("Ping Test").tag(true)
          }.pickerStyle(.segmented).labelsHidden()
          if showPing {
            PingSidebar(m: m)
          } else if let s {
            Side(m: m, s: s)
          } else {
            ContentUnavailableView(
              "측정 대기", systemImage: "waveform.path.ecg",
              description: Text("Start에서 실측 또는 DEMO를 선택하세요."))
          }
        }.frame(width: 300)
      }.frame(minHeight: 270)
      Log(m: m, events: events, focus: $focus).frame(minHeight: 115, maxHeight: 185)
    }.padding(18).frame(minWidth: 990, minHeight: 660)
      .onChange(of: roam?.id) { _, id in
        highlightedID = active ? id : nil
      }
      .onChange(of: active) { _, live in if !live { highlightedID = nil } }
      .task(id: highlightedID) {
        guard let id = highlightedID else { return }
        do { try await Task.sleep(for: .seconds(3.5)) } catch { return }
        if highlightedID == id { highlightedID = nil }
      }
      .onChange(of: phase, initial: true) { _, current in
        if current == .active { m.checkLocation() }
      }
      .sheet(isPresented: $setup) {
        Setup(m: m, c: draft).onDisappear {
          focus = nil
          metric = .rssi
        }
      }
      .alert(
        "Roaming Monitor",
        isPresented: Binding(get: { !m.message.isEmpty }, set: { _ in m.message = "" })
      ) {
        Button("OK") { m.message = "" }
      } message: {
        Text(m.message)
      }
  }
}
@main struct MonitorApp: App {
  var body: some Scene {
    Window("Wi-Fi Roaming Monitor", id: "main") { Dashboard() }.defaultSize(
      width: 1180, height: 820)
  }
}

struct PingSidebar: View {
  @ObservedObject var m: Model
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("ICMP · IPv4").bold()
          Spacer()
          Text(m.replay ? "기록" : m.paused ? "일시정지" : "1초 간격 · 900 ms 제한").foregroundStyle(
            .secondary)
        }.font(.caption)
        ForEach(PingTarget.allCases, id: \.self) { target in
          let history = m.rows.filter { $0.kind == "ping" && $0.source == target.rawValue }
          let last = history.last
          let enabled = m.pingTargets.contains(target)
          let title = target == .gateway ? "로컬 게이트웨이" : "외부"
          let address =
            last?.target ?? (target == .gateway ? "Wi-Fi IPv4 자동 감지" : PingTarget.publicIP)
          VStack(alignment: .leading, spacing: 7) {
            if m.replay {
              Text(title).bold()
            } else {
              Toggle(
                title,
                isOn: Binding(
                  get: { m.pingTargets.contains(target) },
                  set: { on in
                    if on { m.pingTargets.insert(target) } else { m.pingTargets.remove(target) }
                  })
              ).toggleStyle(.switch).disabled(m.busy)
            }
            Text(address).font(.body.monospaced()).textSelection(.enabled)
            if let last {
              let current = history.suffix(60).reversed().prefix {
                $0.target == last.target && $0.segment == last.segment
              }
              let valid = current.filter { $0.eligible }
              let rtts = valid.compactMap { $0.rtt }
              let loss = mean(valid.map { $0.result == "ok" ? 0 : 100 })
              HStack {
                Text(
                  last.result == "ok"
                    ? fmt(last.rtt) + " ms" : last.result == "invalid" ? "N/A" : "응답 시간 초과"
                )
                .font(.title3.bold()).foregroundStyle(
                  last.result == "ok" ? Color.teal : Color.orange)
                Spacer()
                Text(m.replay || !enabled || m.paused ? "마지막 기록" : "#" + show(last.seq))
                  .foregroundStyle(.secondary)
              }
              if !last.reason.isEmpty { Text(last.reason).foregroundStyle(.orange) }
              HStack(spacing: 2) {
                ForEach(current.reversed()) { r in
                  Capsule().fill(
                    r.result == "ok" ? Color.teal : r.eligible ? Color.orange : Color.gray
                  )
                  .frame(maxWidth: 6).help(fmt(r.rtt) + " ms · " + r.observedAtUtc)
                }
              }.frame(height: 12)
              LabeledContent("응답 / 전송", value: "\(rtts.count) / \(valid.count)")
              LabeledContent("손실률", value: fmt(loss) + " %")
              LabeledContent("평균 / 최대", value: fmt(mean(rtts)) + " / " + fmt(rtts.max()) + " ms")
              Text(last.observedAtUtc).font(.caption2).foregroundStyle(.secondary)
            } else {
              Text(m.replay ? "기록 없음" : !enabled ? "꺼짐" : m.running ? "측정 대기" : "Start 시 측정")
                .foregroundStyle(.secondary)
            }
          }.font(.callout.monospacedDigit()).padding(12).background(
            .background, in: RoundedRectangle(cornerRadius: 10))
        }
        Text("최근 최대 60회 · 청록은 응답, 주황은 시간 초과, 회색은 측정 불가입니다. ICMP 차단으로 응답이 없을 수 있습니다.").font(.caption)
          .foregroundStyle(.secondary)
      }.padding(4)
    }
  }
}
