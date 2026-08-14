import os

internal enum DiffSignposts {
  private static let log = OSLog(
    subsystem: "com.jeanduplessis.SwiftDiffs",
    category: "performance"
  )

  @inline(__always)
  static func interval<T>(
    _ name: StaticString,
    _ work: () throws -> T
  ) rethrows -> T {
    let identifier = OSSignpostID(log: log)
    os_signpost(.begin, log: log, name: name, signpostID: identifier)
    defer { os_signpost(.end, log: log, name: name, signpostID: identifier) }
    return try work()
  }

  @inline(__always)
  static func begin(_ name: StaticString) -> OSSignpostID {
    let identifier = OSSignpostID(log: log)
    os_signpost(.begin, log: log, name: name, signpostID: identifier)
    return identifier
  }

  @inline(__always)
  static func end(_ name: StaticString, _ identifier: OSSignpostID) {
    os_signpost(.end, log: log, name: name, signpostID: identifier)
  }
}
