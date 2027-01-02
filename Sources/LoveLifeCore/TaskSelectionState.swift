import Foundation

public struct TaskSelectionState: Equatable, Sendable {
    public private(set) var selectedIDs: Set<Int64>
    public private(set) var anchorID: Int64?

    public init(selectedIDs: Set<Int64> = [], anchorID: Int64? = nil) {
        self.selectedIDs = selectedIDs
        self.anchorID = anchorID
    }

    public mutating func selectSingle(id: Int64, orderedIDs: [Int64]) {
        guard orderedIDs.contains(id) else { return }
        selectedIDs = [id]
        anchorID = id
    }

    public mutating func selectRange(to id: Int64, orderedIDs: [Int64]) {
        guard orderedIDs.contains(id) else { return }
        guard let anchor = anchorID,
              let startIndex = orderedIDs.firstIndex(of: anchor),
              let endIndex = orderedIDs.firstIndex(of: id) else {
            selectSingle(id: id, orderedIDs: orderedIDs)
            return
        }
        let lower = min(startIndex, endIndex)
        let upper = max(startIndex, endIndex)
        selectedIDs = Set(orderedIDs[lower...upper])
    }

    public mutating func toggle(id: Int64, orderedIDs: [Int64]) {
        guard orderedIDs.contains(id) else { return }
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
        anchorID = id
    }

    public mutating func selectAll(orderedIDs: [Int64]) {
        selectedIDs = Set(orderedIDs)
        if let anchor = anchorID, orderedIDs.contains(anchor) { return }
        anchorID = orderedIDs.first
    }

    public mutating func prune(keeping validIDs: Set<Int64>) {
        selectedIDs = selectedIDs.intersection(validIDs)
        if let anchor = anchorID, !validIDs.contains(anchor) {
            anchorID = nil
        }
    }

    public mutating func reset() {
        selectedIDs = []
        anchorID = nil
    }
}
