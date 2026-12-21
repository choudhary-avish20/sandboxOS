import Testing
import SandboxCore

@Test func buttonLayout() {
    let buttons: [K8Buttons] = [.up, .down, .left, .right, .a, .b, .start, .select]
    #expect(buttons.map(\.rawValue) == [1, 2, 4, 8, 16, 32, 64, 128])
    let chord: K8Buttons = [.up, .select]
    #expect(chord.rawValue == 0x81)
}
