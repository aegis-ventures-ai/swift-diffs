import SwiftUI

@main
struct SwiftDiffsExampleMacOSApp: App {
  var body: some Scene {
    WindowGroup("Swift Diffs example") {
      BootstrapContent(validation: .current)
    }
    .windowStyle(.hiddenTitleBar)
  }
}
