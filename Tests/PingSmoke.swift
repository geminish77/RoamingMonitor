import CoreWLAN
import Foundation

@main struct PingSmoke {
  static func main() {
    let iface = CWWiFiClient.shared().interface()?.interfaceName ?? ""
    print("Wi-Fi gateway found:", PingTarget.router(iface) != nil)
    let row = PingTarget.echo("lo0", "127.0.0.1", "Local", 1, 1, nowMS())
    print(row.result ?? "-", row.reason, fmt(row.rtt))
    if row.result != "ok" { exit(1) }
    assert(PingTarget.echo("lo0", nil, "Gateway", 2, 1, nowMS()).result == "invalid")
    assert(PingTarget.echo("", nil, "Gateway", 3, 1, nowMS()).result == "invalid")
  }
}
