import CoreLocation
import Foundation

@main struct Smoke {
  static func main() {
    let wlan = WLAN()
    print("Mode", wlan.monitor(), "location", CLLocationManager().authorizationStatus.rawValue)
    for _ in 0..<3 {
      let r = wlan.read(Config())
      print(
        "Interface available", r.interfaceID != nil, "IDs", r.valid, "RSSI", fmt(r.rssi), "noise",
        fmt(r.noise), "band", r.band ?? "-", "Tx mW", fmt(r.mw), r.reason)
      Thread.sleep(forTimeInterval: 0.5)
    }
    wlan.end()
  }
}
