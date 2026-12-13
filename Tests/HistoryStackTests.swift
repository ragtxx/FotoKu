import XCTest
@testable import FotoKu

final class HistoryStackTests: XCTestCase {

    private func state(withSteps n: Int) -> EditState {
        var s = EditState()
        for _ in 0..<n {
            s.steps.append(EditStep.rotating90(1))
        }
        return s
    }

    func testStartsWithInitialState() {
        let h = HistoryStack(initial: EditState(), label: "Awal")
        XCTAssertEqual(h.entries.count, 1)
        XCTAssertEqual(h.index, 0)
        XCTAssertFalse(h.canUndo)
        XCTAssertFalse(h.canRedo)
    }

    func testPushUndoRedo() {
        var h = HistoryStack(initial: EditState(), label: "Awal")
        h.push(state(withSteps: 1), label: "A")
        h.push(state(withSteps: 2), label: "B")
        XCTAssertEqual(h.current.steps.count, 2)
        XCTAssertTrue(h.canUndo)
        XCTAssertFalse(h.canRedo)

        let afterUndo = h.undo()
        XCTAssertEqual(afterUndo?.steps.count, 1)
        XCTAssertTrue(h.canRedo)

        let afterRedo = h.redo()
        XCTAssertEqual(afterRedo?.steps.count, 2)
        XCTAssertFalse(h.canRedo)
    }

    func testPushAfterUndoDropsRedoBranch() {
        var h = HistoryStack(initial: EditState(), label: "Awal")
        h.push(state(withSteps: 1), label: "A")
        h.push(state(withSteps: 2), label: "B")
        h.undo()
        h.push(state(withSteps: 5), label: "C")
        XCTAssertEqual(h.entries.count, 3)
        XCTAssertFalse(h.canRedo)
        XCTAssertEqual(h.current.steps.count, 5)
    }

    func testJump() {
        var h = HistoryStack(initial: EditState(), label: "Awal")
        h.push(state(withSteps: 1), label: "A")
        h.push(state(withSteps: 2), label: "B")
        h.push(state(withSteps: 3), label: "C")
        let s = h.jump(to: 1)
        XCTAssertEqual(s?.steps.count, 1)
        XCTAssertEqual(h.index, 1)
        XCTAssertNil(h.jump(to: 99))
        XCTAssertNil(h.jump(to: -1))
    }

    func testUndoAtStartReturnsNil() {
        var h = HistoryStack(initial: EditState(), label: "Awal")
        XCTAssertNil(h.undo())
        XCTAssertNil(h.redo())
    }

    func testMaxEntriesKeepsInitialState() {
        var h = HistoryStack(initial: EditState(), label: "Awal")
        for i in 1...(HistoryStack.maxEntries + 30) {
            h.push(state(withSteps: i), label: "Langkah \(i)")
        }
        XCTAssertEqual(h.entries.count, HistoryStack.maxEntries)
        XCTAssertEqual(h.entries[0].label, "Awal")
        XCTAssertEqual(h.index, h.entries.count - 1)
    }

    func testResetIsUndoable() {
        var h = HistoryStack(initial: EditState(), label: "Awal")
        h.push(state(withSteps: 3), label: "A")
        h.reset(label: "Reset")
        XCTAssertTrue(h.current.steps.isEmpty)
        XCTAssertTrue(h.canUndo)
        let back = h.undo()
        XCTAssertEqual(back?.steps.count, 3)
    }

    func testEditStateCodableRoundTrip() throws {
        var s = EditState()
        s.steps.append(EditStep.adjusting(AdjustParams(brightness: 0.3)))
        s.steps.append(EditStep.cropping(CropParams(x: 0.1, y: 0.2, w: 0.5, h: 0.6, angle: 3)))
        s.steps.append(EditStep.flipping(horizontal: true, vertical: false))
        let data = try JSONEncoder().encode(s)
        let decoded = try JSONDecoder().decode(EditState.self, from: data)
        XCTAssertEqual(decoded, s)
    }
}
