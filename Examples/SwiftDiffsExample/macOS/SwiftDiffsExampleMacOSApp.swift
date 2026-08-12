import SwiftUI

@main
struct SwiftDiffsExampleMacOSApp: App {
  var body: some Scene {
    WindowGroup {
      BootstrapContent(validation: .current)
    }
  }
}
