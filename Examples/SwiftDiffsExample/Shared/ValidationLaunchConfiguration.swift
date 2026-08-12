import Foundation

enum ValidationLayout: String, Equatable {
  case automatic
  case unified
  case sideBySide
}

enum ValidationAppearance: String, Equatable {
  case system
  case light
  case dark
}

enum ValidationContext: String, Equatable {
  case collapsed
  case expanded
}

struct ValidationLaunchConfiguration: Equatable {
  let fixtureID: String?
  let layout: ValidationLayout
  let appearance: ValidationAppearance
  let context: ValidationContext

  static var current: Self {
    Self(arguments: ProcessInfo.processInfo.arguments)
  }

  init(arguments: [String]) {
    fixtureID = Self.value(after: "-validationFixture", in: arguments)
    layout =
      Self.value(after: "-validationLayout", in: arguments)
      .flatMap(ValidationLayout.init(rawValue:)) ?? .automatic
    appearance =
      Self.value(after: "-validationAppearance", in: arguments)
      .flatMap(ValidationAppearance.init(rawValue:)) ?? .system
    context =
      Self.value(after: "-validationContext", in: arguments)
      .flatMap(ValidationContext.init(rawValue:)) ?? .collapsed
  }

  private static func value(after flag: String, in arguments: [String]) -> String? {
    guard let flagIndex = arguments.firstIndex(of: flag) else {
      return nil
    }

    let valueIndex = arguments.index(after: flagIndex)
    guard arguments.indices.contains(valueIndex) else {
      return nil
    }

    return arguments[valueIndex]
  }
}
