@testable import SimulatorScreenCapture
import Testing

@Suite
struct DisplaySelectionTests {
    @Test(arguments: [[1, 3], [3, 1]] as [[UInt32]])
    func receive_PanelSwitch_FinishesOnce(_ panels: [UInt32]) {
        var selection = DisplaySelection(builtIn: [1, 3])
        #expect(selection.receive([panels[0]]) == .selected)
        #expect(selection.screenID == panels[0])
        #expect(selection.receive([panels[1]]) == .finish)
        #expect(selection.receive([panels[0]]) == .unchanged)
        #expect(selection.receive(nil) == .unchanged)
        #expect(selection.ended)
    }

    @Test
    func receive_RotationPartialFoldOrAmbiguousSnapshot_KeepsSession() {
        var selection = DisplaySelection(builtIn: [1, 3])
        #expect(selection.receive([]) == .unchanged)
        #expect(selection.receive([2]) == .unchanged)
        #expect(selection.receive([3]) == .selected)
        #expect(selection.receive([3]) == .unchanged)
        #expect(selection.receive([1, 3]) == .unchanged)
        #expect(selection.receive([]) == .unchanged)
        #expect(selection.screenID == 3)
        #expect(!selection.ended)
    }

    @Test
    func receive_NoInitialDisplay_FailsClosed() {
        var selection = DisplaySelection(builtIn: [1, 3])
        #expect(selection.receive(nil) == .finish)
        #expect(selection.screenID == nil)
        #expect(selection.receive([1]) == .unchanged)
    }

    @Test
    func receive_LostMonitor_FinishesWithoutSelectingAnotherScreen() {
        var selection = DisplaySelection(builtIn: [1, 3])
        #expect(selection.receive([1]) == .selected)
        #expect(selection.receive(nil) == .finish)
        #expect(selection.receive([3]) == .unchanged)
    }
}
