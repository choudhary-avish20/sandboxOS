import Testing
import SandboxCore

// Specification check for TESTI + JZ, independent of the CPU decoder.
@Test func steeringIgnoresUnrelatedButtons() {
    let directions: [K8Buttons] = [.up, .down, .left, .right]
    for sample in UInt8.min...UInt8.max {
        for (bit, direction) in directions.enumerated() {
            let zero = (sample & direction.rawValue) == 0
            let expectedPress = (sample >> bit) % 2 == 1
            #expect(!zero == expectedPress)
        }
    }
}
