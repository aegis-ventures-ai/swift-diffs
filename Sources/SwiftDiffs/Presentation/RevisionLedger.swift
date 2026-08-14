import Foundation

/// Tracks the latest asynchronous view revision and identifies stale results.
internal struct RevisionLedger: Hashable, Sendable {
  private(set) var current = 0

  @discardableResult
  mutating func advance() -> Int {
    current &+= 1
    return current
  }

  func isCurrent(_ revision: Int) -> Bool {
    revision == current
  }
}
