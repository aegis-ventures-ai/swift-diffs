import Foundation

extension DiffDocument {
  /// Parses, compares, and prepares input away from the view's rendering boundary.
  public static func prepare(from input: DiffInput) async throws -> DiffDocument {
    try checkCancellation()
    let keyWorker = Task.detached(priority: .utility) {
      try Task.checkCancellation()
      return PreparationKey.make(input)
    }
    let key = try await withTaskCancellationHandler {
      try await keyWorker.value
    } onCancel: {
      keyWorker.cancel()
    }
    if let cached = await PreparedDocumentCache.shared.value(for: key) {
      try checkCancellation()
      return DiffDocument(prepared: cached)
    }
    let worker = Task.detached(priority: .userInitiated) {
      try Task.checkCancellation()
      return try PreparationEngine.prepare(input)
    }
    let prepared = try await withTaskCancellationHandler {
      try await worker.value
    } onCancel: {
      worker.cancel()
    }
    try checkCancellation()
    await PreparedDocumentCache.shared.insert(prepared, for: key)
    try checkCancellation()
    return DiffDocument(prepared: prepared)
  }

  private static func checkCancellation() throws {
    if Task.isCancelled {
      throw CancellationError()
    }
  }
}

private enum PreparationKey {
  static func make(_ input: DiffInput) -> String {
    let version = PreparationEngine.preparationVersion
    switch input {
    case let .unifiedPatch(patch):
      return "v\(version)|patch|\(stableDigest(patch))|\(patch.utf8.count)"
    case let .files(old, new):
      return "v\(version)|files|\(key(old))|\(key(new))"
    }
  }

  private static func key(_ file: DiffFile?) -> String {
    guard let file else { return "nil" }
    let path = file.path.map { "path:\(stableDigest($0))|\($0.utf8.count)" } ?? "path:nil"
    let language = file.language?.rawValue ?? "auto"
    return "\(path):\(stableDigest(file.contents)):\(stableDigest(language))|\(file.contents.utf8.count)"
  }
}

internal actor PreparedDocumentCache {
  static let shared = PreparedDocumentCache()

  private struct Entry: Sendable {
    let document: PreparedDiff
    let cost: Int
    let stamp: UInt64
  }

  private var entries: [String: Entry] = [:]
  private var stamp: UInt64 = 0
  private var cost = 0
  private let ceiling = 8 * 1024 * 1024

  func value(for key: String) -> PreparedDiff? {
    guard let entry = entries[key] else { return nil }
    stamp &+= 1
    entries[key] = Entry(document: entry.document, cost: entry.cost, stamp: stamp)
    return entry.document
  }

  func insert(_ document: PreparedDiff, for key: String) {
    let entryCost = max(1, document.estimatedCost)
    guard entryCost <= ceiling else { return }
    if let previous = entries.removeValue(forKey: key) {
      cost -= previous.cost
    }
    stamp &+= 1
    entries[key] = Entry(document: document, cost: entryCost, stamp: stamp)
    let updatedCost = cost.addingReportingOverflow(entryCost)
    cost = updatedCost.overflow ? Int.max : updatedCost.partialValue
    evictIfNeeded()
  }

  func clearNonVisible() {
    entries.removeAll(keepingCapacity: true)
    cost = 0
  }

  var currentCost: Int {
    cost
  }

  var entryCount: Int {
    entries.count
  }

  private func evictIfNeeded() {
    while cost > ceiling, let oldest = entries.min(by: { $0.value.stamp < $1.value.stamp }) {
      entries.removeValue(forKey: oldest.key)
      cost -= oldest.value.cost
    }
  }
}
