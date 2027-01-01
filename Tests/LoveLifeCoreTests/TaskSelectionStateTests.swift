import Foundation
import Testing
import LoveLifeCore

struct TaskSelectionStateTests {
    private let order: [Int64] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

    @Test func selectSingleSetsSelectionAndAnchorAndIgnoresOutOfOrderIDs() {
        var state = TaskSelectionState()
        state.selectSingle(id: 3, orderedIDs: order)
        #expect(state.selectedIDs == [3])
        #expect(state.anchorID == 3)

        state.selectSingle(id: 7, orderedIDs: order)
        #expect(state.selectedIDs == [7])
        #expect(state.anchorID == 7)

        state.selectSingle(id: 99, orderedIDs: order)
        #expect(state.selectedIDs == [7])
        #expect(state.anchorID == 7)

        state.selectSingle(id: 2, orderedIDs: [])
        #expect(state.selectedIDs == [7])
        #expect(state.anchorID == 7)
    }

    @Test func selectRangeSelectsForwardAndReverseContiguousSpanAcrossOffscreenIDsAndKeepsAnchor() {
        var state = TaskSelectionState()
        state.selectSingle(id: 4, orderedIDs: order)
        state.selectRange(to: 9, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...9))
        #expect(state.anchorID == 4)

        state.selectRange(to: 6, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...6))
        #expect(state.anchorID == 4)

        state.selectRange(to: 1, orderedIDs: order)
        #expect(state.selectedIDs == Set(1...4))
        #expect(state.anchorID == 4)

        state.selectRange(to: 12, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...12))
        #expect(state.anchorID == 4)

        state.selectRange(to: 999, orderedIDs: order)
        #expect(state.selectedIDs == Set(4...12))
        #expect(state.anchorID == 4)
    }

    @Test func selectRangeFallsBackToSingleWhenAnchorMissingOrOutsideCurrentOrderedIDs() {
        var nilAnchor = TaskSelectionState(selectedIDs: [2, 5], anchorID: nil)
        nilAnchor.selectRange(to: 6, orderedIDs: order)
        #expect(nilAnchor.selectedIDs == [6])
        #expect(nilAnchor.anchorID == 6)

        let filtered: [Int64] = [1, 2, 3]
        var outsideAnchor = TaskSelectionState(selectedIDs: [10], anchorID: 10)
        outsideAnchor.selectRange(to: 3, orderedIDs: filtered)
        #expect(outsideAnchor.selectedIDs == [3])
        #expect(outsideAnchor.anchorID == 3)

        outsideAnchor.selectRange(to: 77, orderedIDs: filtered)
        #expect(outsideAnchor.selectedIDs == [3])
        #expect(outsideAnchor.anchorID == 3)
    }

    @Test func toggleAddsRemovesAndUpdatesAnchorEvenWhenRemovingLastSelected() {
        var state = TaskSelectionState()
        state.toggle(id: 1, orderedIDs: order)
        #expect(state.selectedIDs == [1] && state.anchorID == 1)

        state.toggle(id: 3, orderedIDs: order)
        #expect(state.selectedIDs == [1, 3] && state.anchorID == 3)

        state.toggle(id: 2, orderedIDs: order)
        #expect(state.selectedIDs == [1, 2, 3] && state.anchorID == 2)

        state.toggle(id: 1, orderedIDs: order)
        #expect(state.selectedIDs == [2, 3] && state.anchorID == 1)

        state.toggle(id: 2, orderedIDs: order)
        state.toggle(id: 3, orderedIDs: order)
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == 3)

        state.toggle(id: 99, orderedIDs: order)
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == 3)
    }

    @Test func selectAllUsesOnlyGivenOrderedIDsAndKeepsOrRepairsAnchor() {
        var state = TaskSelectionState(selectedIDs: [999], anchorID: 999)
        state.selectAll(orderedIDs: [5, 10, 15])
        #expect(state.selectedIDs == [5, 10, 15])
        #expect(state.anchorID == 5)

        var anchored = TaskSelectionState(selectedIDs: [10], anchorID: 10)
        anchored.selectAll(orderedIDs: [5, 10, 15, 20])
        #expect(anchored.selectedIDs == [5, 10, 15, 20])
        #expect(anchored.anchorID == 10)

        state.selectAll(orderedIDs: [])
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == nil)
    }

    @Test func pruneRemovesMissingIDsAndClearsInvalidAnchorAndResetClearsAll() {
        var state = TaskSelectionState(selectedIDs: [1, 2, 3, 4], anchorID: 4)
        state.prune(keeping: [2, 4, 9])
        #expect(state.selectedIDs == [2, 4])
        #expect(state.anchorID == 4)

        state.prune(keeping: [2, 3])
        #expect(state.selectedIDs == [2])
        #expect(state.anchorID == nil)

        var nilAnchor = TaskSelectionState(selectedIDs: [5], anchorID: nil)
        nilAnchor.prune(keeping: [5, 6])
        #expect(nilAnchor.selectedIDs == [5])
        #expect(nilAnchor.anchorID == nil)

        state.reset()
        #expect(state.selectedIDs.isEmpty)
        #expect(state.anchorID == nil)
    }
}

