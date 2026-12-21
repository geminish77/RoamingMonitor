import SwiftUI
@main struct BannerPreview {
  @MainActor static func main() throws {
    var detector = Detector()
    var first = Demo.sample(17), next = Demo.sample(18)
    _ = detector.accept(&first,Config())
    let event = detector.accept(&next,Config())!
    precondition(event.isRoam && event.deltaRSSI == 12)
    let view = VStack(spacing: 12) {
      AssociationBanner(sample:first,lastRoam:nil,count:0,status:"현재 연결",highlight:false)
      AssociationBanner(sample:next,lastRoam:event,count:1,status:"현재 연결",highlight:true)
    }.frame(width:954).padding().background(Color.white).environment(\.colorScheme,.light)
    let renderer=ImageRenderer(content:view)
    guard let image=renderer.cgImage else {fatalError("No image")}
    let data=NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:])!
    try data.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
  }
}
