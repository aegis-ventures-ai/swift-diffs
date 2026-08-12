import SwiftUI

struct BootstrapContent: View {
  let validation: ValidationLaunchConfiguration

  var body: some View {
    VStack(spacing: 12) {
      Text("Swift Diffs example")
        .font(.headline)
      Text("Setup-only shell")
        .foregroundStyle(.secondary)

      if let fixtureID = validation.fixtureID {
        Text("Fixture: \(fixtureID)")
          .font(.footnote)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .accessibilityIdentifier("swift-diffs-example-bootstrap")
  }
}
