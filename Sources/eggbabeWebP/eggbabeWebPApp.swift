import AppKit
import SwiftUI

final class EggbabeWebPAppDelegate: NSObject, NSApplicationDelegate {
  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApplication.shared.applicationIconImage = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
  }
}

@main
struct EggbabeWebPApp: App {
  @NSApplicationDelegateAdaptor(EggbabeWebPAppDelegate.self) private var appDelegate
  @StateObject private var model = AppModel()

  var body: some Scene {
    WindowGroup {
      ContentView(model: model)
        .frame(minWidth: 780, minHeight: 640)
    }
    .windowStyle(.hiddenTitleBar)
    .defaultSize(width: 860, height: 720)
  }
}
