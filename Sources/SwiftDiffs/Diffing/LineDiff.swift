import Foundation

internal enum LineDiffer {
  static let maximumWorkCells = 2_000_000

  static func operations(old: [String], new: [String]) throws -> [DiffOperation] {
    try DiffSignposts.interval("line diffing") {
      try checkCancellation()
      let cells = old.count.multipliedReportingOverflow(by: new.count)
      guard !cells.overflow else {
        return try fallbackOperations(
          oldCount: old.count,
          newCount: new.count,
          oldOffset: 0,
          newOffset: 0
        )
      }

    let anchors = try patienceAnchors(old: old, new: new)
    if anchors.isEmpty {
      if cells.partialValue > maximumWorkCells {
        return try fallbackOperations(
          oldCount: old.count,
          newCount: new.count,
          oldOffset: 0,
          newOffset: 0
        )
      }
      return try myersOperations(
        old: old,
        new: new,
        oldOffset: 0,
        newOffset: 0
      )
    }

    var operations: [DiffOperation] = []
    var oldStart = 0
    var newStart = 0
    for anchor in anchors {
      try checkCancellation()
      operations.append(
        contentsOf: try regionOperations(
          old: old,
          new: new,
          oldRange: oldStart..<anchor.old,
          newRange: newStart..<anchor.new
        ))
      operations.append(.equal(old: anchor.old, new: anchor.new))
      oldStart = anchor.old + 1
      newStart = anchor.new + 1
    }
    operations.append(
      contentsOf: try regionOperations(
        old: old,
        new: new,
        oldRange: oldStart..<old.count,
        newRange: newStart..<new.count
      ))
      try checkCancellation()
      return operations
    }
  }

  private static func checkCancellation() throws {
    if Task.isCancelled {
      throw CancellationError()
    }
  }

  private static func myersOperations(
    old: [String],
    new: [String],
    oldOffset: Int,
    newOffset: Int
  ) throws -> [DiffOperation] {
    // Myers' divide-and-conquer reconstruction keeps only the forward and
    // reverse furthest-reaching frontiers for the current middle split. It
    // avoids retaining a frontier trace for every edit distance.
    try checkCancellation()
    guard !old.isEmpty, !new.isEmpty else {
      return try fallbackOperations(
        oldCount: old.count,
        newCount: new.count,
        oldOffset: oldOffset,
        newOffset: newOffset
      )
    }
    if old == new {
      var operations: [DiffOperation] = []
      operations.reserveCapacity(old.count)
      for index in old.indices {
        if index.isMultiple(of: 1_024) {
          try checkCancellation()
        }
        operations.append(.equal(old: oldOffset + index, new: newOffset + index))
      }
      return operations
    }
    if old.count == 1 {
      guard let match = new.firstIndex(of: old[0]) else {
        return try fallbackOperations(
          oldCount: old.count,
          newCount: new.count,
          oldOffset: oldOffset,
          newOffset: newOffset
        )
      }
      var operations: [DiffOperation] = []
      operations.reserveCapacity(new.count)
      for index in new[..<match].indices {
        try checkCancellation()
        operations.append(.insert(new: newOffset + index))
      }
      operations.append(.equal(old: oldOffset, new: newOffset + match))
      for index in new[new.index(after: match)...].indices {
        try checkCancellation()
        operations.append(.insert(new: newOffset + index))
      }
      return operations
    }
    if new.count == 1 {
      guard let match = old.firstIndex(of: new[0]) else {
        return try fallbackOperations(
          oldCount: old.count,
          newCount: new.count,
          oldOffset: oldOffset,
          newOffset: newOffset
        )
      }
      var operations: [DiffOperation] = []
      operations.reserveCapacity(old.count)
      for index in old[..<match].indices {
        try checkCancellation()
        operations.append(.delete(old: oldOffset + index))
      }
      operations.append(.equal(old: oldOffset + match, new: newOffset))
      for index in old[old.index(after: match)...].indices {
        try checkCancellation()
        operations.append(.delete(old: oldOffset + index))
      }
      return operations
    }

    let split = try middleSplit(old: old, new: new)
    guard (split.old > 0 || split.new > 0),
      (split.old < old.count || split.new < new.count)
    else {
      // A non-equal region should always have an interior Myers split. Keep
      // malformed frontier state from recursing forever if an integer or
      // boundary invariant is ever violated.
      return try fallbackOperations(
        oldCount: old.count,
        newCount: new.count,
        oldOffset: oldOffset,
        newOffset: newOffset
      )
    }

    return try myersOperations(
      old: Array(old[..<split.old]),
      new: Array(new[..<split.new]),
      oldOffset: oldOffset,
      newOffset: newOffset
    ) + myersOperations(
      old: Array(old[split.old...]),
      new: Array(new[split.new...]),
      oldOffset: oldOffset + split.old,
      newOffset: newOffset + split.new
    )
  }

  private static func middleSplit(
    old: [String],
    new: [String]
  ) throws -> (old: Int, new: Int) {
    let oldCount = old.count
    let newCount = new.count
    let total = oldCount.addingReportingOverflow(newCount)
    guard !total.overflow else {
      return (oldCount / 2, newCount / 2)
    }
    let maximumDistance = (total.partialValue + 1) / 2
    let delta = oldCount - newCount
    let offset = maximumDistance + 1
    let frontierSize = (maximumDistance * 2) + 3
    var forward = Array(repeating: -1, count: frontierSize)
    var reverse = Array(repeating: -1, count: frontierSize)
    forward[offset + 1] = 0
    reverse[offset + 1] = 0

    for distance in 0...maximumDistance {
      try checkCancellation()

      // Search from the beginning. When the length delta is odd, this
      // frontier overlaps the reverse frontier from the preceding wave.
      for diagonal in stride(from: -distance, through: distance, by: 2) {
        let index = offset + diagonal
        var x: Int
        let cameFromInsertion = diagonal == -distance
          || (diagonal != distance && forward[index - 1] < forward[index + 1])
        if cameFromInsertion {
          x = forward[index + 1]
        } else {
          x = forward[index - 1] + 1
        }
        var y = x - diagonal
        let snakeStartX = x
        let snakeStartY = y
        while x >= 0, y >= 0, x < oldCount, y < newCount, old[x] == new[y] {
          if x.isMultiple(of: 1_024) {
            try checkCancellation()
          }
          x += 1
          y += 1
        }
        forward[index] = x

        guard delta.isMultiple(of: 2) == false else { continue }
        let reverseDiagonal = delta - diagonal
        let previousDistance = distance - 1
        guard previousDistance >= 0,
          reverseDiagonal >= -previousDistance,
          reverseDiagonal <= previousDistance
        else {
          continue
        }
        let reverseIndex = offset + reverseDiagonal
        let reverseX = reverse[reverseIndex]
        if reverseX >= 0, x + reverseX >= oldCount {
          var splitX = snakeStartX
          var splitY = snakeStartY
          if splitX == oldCount, splitY == newCount, x == snakeStartX {
            if cameFromInsertion {
              splitY -= 1
            } else {
              splitX -= 1
            }
          }
          return (splitX, splitY)
        }
      }

      // Search from the end. When the length delta is even, this frontier
      // overlaps the forward frontier from the current wave.
      for diagonal in stride(from: -distance, through: distance, by: 2) {
        let index = offset + diagonal
        var x: Int
        if diagonal == -distance
          || (diagonal != distance && reverse[index - 1] < reverse[index + 1]) {
          x = reverse[index + 1]
        } else {
          x = reverse[index - 1] + 1
        }
        var y = x - diagonal
        while x >= 0, y >= 0, x < oldCount, y < newCount,
          old[oldCount - x - 1] == new[newCount - y - 1] {
          if x.isMultiple(of: 1_024) {
            try checkCancellation()
          }
          x += 1
          y += 1
        }
        reverse[index] = x

        guard delta.isMultiple(of: 2) else { continue }
        let forwardDiagonal = delta - diagonal
        guard forwardDiagonal >= -distance, forwardDiagonal <= distance else {
          continue
        }
        let forwardX = forward[offset + forwardDiagonal]
        if forwardX >= 0, forwardX + x >= oldCount {
          return (oldCount - x, newCount - y)
        }
      }
    }

    return (oldCount / 2, newCount / 2)
  }

  private static func fallbackOperations(
    oldCount: Int,
    newCount: Int,
    oldOffset: Int,
    newOffset: Int
  ) throws -> [DiffOperation] {
    var operations: [DiffOperation] = []
    operations.reserveCapacity(oldCount + newCount)
    for index in 0..<oldCount {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      operations.append(.delete(old: oldOffset + index))
    }
    for index in 0..<newCount {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      operations.append(.insert(new: newOffset + index))
    }
    return operations
  }

  private static func regionOperations(
    old: [String],
    new: [String],
    oldRange: Range<Int>,
    newRange: Range<Int>
  ) throws -> [DiffOperation] {
    let oldCount = oldRange.count
    let newCount = newRange.count
    let cells = oldCount.multipliedReportingOverflow(by: newCount)
    if cells.overflow || cells.partialValue > maximumWorkCells {
      return try fallbackOperations(
        oldCount: oldCount,
        newCount: newCount,
        oldOffset: oldRange.lowerBound,
        newOffset: newRange.lowerBound
      )
    }
    return try myersOperations(
      old: Array(old[oldRange]),
      new: Array(new[newRange]),
      oldOffset: oldRange.lowerBound,
      newOffset: newRange.lowerBound
    )
  }

  private static func patienceAnchors(
    old: [String],
    new: [String]
  ) throws -> [(old: Int, new: Int)] {
    var oldPositions: [String: [Int]] = [:]
    var newPositions: [String: [Int]] = [:]
    for (index, line) in old.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      oldPositions[line, default: []].append(index)
    }
    for (index, line) in new.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      newPositions[line, default: []].append(index)
    }

    var candidates: [(old: Int, new: Int)] = []
    for (index, line) in old.enumerated() {
      if index.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      guard oldPositions[line]?.count == 1, newPositions[line]?.count == 1,
        let newIndex = newPositions[line]?.first
      else {
        continue
      }
      candidates.append((index, newIndex))
    }
    guard !candidates.isEmpty else { return [] }

    var tails: [Int] = []
    var tailCandidateIndices: [Int] = []
    var predecessors = Array(repeating: -1, count: candidates.count)
    for candidateIndex in candidates.indices {
      if candidateIndex.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      let value = candidates[candidateIndex].new
      var lower = 0
      var upper = tails.count
      while lower < upper {
        let middle = (lower + upper) / 2
        if tails[middle] < value {
          lower = middle + 1
        } else {
          upper = middle
        }
      }
      if lower > 0 {
        predecessors[candidateIndex] = tailCandidateIndices[lower - 1]
      }
      if lower == tails.count {
        tails.append(value)
        tailCandidateIndices.append(candidateIndex)
      } else {
        tails[lower] = value
        tailCandidateIndices[lower] = candidateIndex
      }
    }

    var result: [(old: Int, new: Int)] = []
    var cursor = tailCandidateIndices.last
    var reconstructionSteps = 0
    while let candidateIndex = cursor {
      reconstructionSteps += 1
      if reconstructionSteps.isMultiple(of: 1_024) {
        try checkCancellation()
      }
      result.append(candidates[candidateIndex])
      let predecessor = predecessors[candidateIndex]
      cursor = predecessor >= 0 ? predecessor : nil
    }
    return result.reversed()
  }

  static func grouped(_ operations: [DiffOperation]) -> [LineGroup] {
    var groups: [LineGroup] = []
    for operation in operations {
      let kind: LineGroup.Kind
      let oldIndex: Int?
      let newIndex: Int?
      switch operation {
      case let .equal(old, new):
        kind = .context
        oldIndex = old
        newIndex = new
      case let .delete(old):
        kind = .deletion
        oldIndex = old
        newIndex = nil
      case let .insert(new):
        kind = .insertion
        oldIndex = nil
        newIndex = new
      }

      if let lastIndex = groups.indices.last, sameKind(groups[lastIndex].kind, kind) {
        if let oldIndex {
          groups[lastIndex].oldIndices.append(oldIndex)
        }
        if let newIndex {
          groups[lastIndex].newIndices.append(newIndex)
        }
      } else {
        groups.append(
          LineGroup(
            kind: kind,
            oldIndices: oldIndex.map { [$0] } ?? [],
            newIndices: newIndex.map { [$0] } ?? []
          )
        )
      }
    }
    return groups
  }

  private static func sameKind(_ lhs: LineGroup.Kind, _ rhs: LineGroup.Kind) -> Bool {
    switch (lhs, rhs) {
    case (.context, .context), (.deletion, .deletion), (.insertion, .insertion):
      return true
    default:
      return false
    }
  }
}
