import SwiftUI

@main
struct EggbabeWebPApp: App {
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
