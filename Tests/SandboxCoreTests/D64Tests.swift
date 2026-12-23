import Testing
@testable import SandboxCore

// Independent guest bytes: LOAD R0,[4200], STORE R0,[destination], JMP 8000.
private func echo(_ model: Processor, to destination: UInt16 = 0x4000,
                  a: RAMModule? = .m4K, b: RAMModule? = nil) throws -> Machine {
    var config = MachineConfiguration()
    config.processor = model
    config.slotA = a
    config.slotB = b
    var machine = Machine(configuration: config)
    try machine.insert([
        0x11,0,0,0x42,
        0x12,0,UInt8(truncatingIfNeeded: destination),UInt8(destination >> 8),
        0x30,0,0x80
    ])
    try machine.powerOn()
    return machine
}

private let processors: [Processor] = [.s8, .s8T]

@Test(arguments: processors)
func everyButtonCombination(_ model: Processor) throws {
    var machine = try echo(model)
    // D64 puts the most significant bit at the left edge.
    let leftToRight: [K8Buttons] = [.select,.start,.b,.a,.right,.left,.down,.up]
    for raw in UInt8.min...UInt8.max {
        let keys = K8Buttons(rawValue: raw)
        let before = try #require(machine.bus?.frame)
        machine.step(input: keys)
        #expect(machine.bus?.input == keys && machine.cpu.r0 == raw)
        #expect(machine.bus?.frame == before && machine.cpu.zero == (raw == 0))
        machine.step(input: []) // release between LOAD and STORE
        let after = try #require(machine.bus?.frame)
        #expect(machine.bus?.input == [] && after.bytes[0] == raw)
        #expect(after.bytes.dropFirst().allSatisfy { $0 == 0 })
        for (x, button) in leftToRight.enumerated() {
            #expect(after.pixel(x: x, y: 0) == keys.contains(button))
        }
        machine.step()
        #expect(machine.cpu.pc == 0x8000 && machine.state == .running)
    }
}

@Test(arguments: processors)
func everyDisplayPixel(_ model: Processor) throws {
    // Walk the display in raster order using a single illuminated bit per write.
    for offset in 0..<512 {
        var machine = try echo(model, to: UInt16(0x4000 + offset))
        for bit in 0..<8 {
            machine.step(input: K8Buttons(rawValue: 128 >> bit))
            machine.step()
            let frame = try #require(machine.bus?.frame)
            let position = offset * 8 + bit
            #expect(frame.pixel(x: position % 64, y: position / 64) == true)
            #expect(frame.pixel(x: (position + 1) % 64, y: position / 64) == false)
            machine.step()
        }
        #expect(machine.bus?.ram.first == 0 && machine.bus?.ram.last == 0)
    }
}

@Test(arguments: processors)
func frameLifetimeAndBounds(_ model: Processor) throws {
    var controller = ExecutionController(machine: try echo(model))
    let blank = try #require(controller.machine.bus?.frame)
    #expect(blank.bytes == [UInt8](repeating: 0, count: 512))
    for bad in [Int.min, -1, 64, Int.max] {
        #expect(blank.pixel(x: bad, y: 0) == nil)
        #expect(blank.pixel(x: 0, y: bad) == nil)
    }
    _ = controller.run(budget: 3, input: [.select, .up])
    let lit = try #require(controller.machine.bus?.frame)
    #expect(lit.pixel(x: 0, y: 0) == true && lit.pixel(x: 7, y: 0) == true)
    _ = controller.run(budget: 3)
    #expect(controller.machine.bus?.frame == blank)
    _ = controller.run(budget: 3, input: [.a])
    try controller.reset()
    #expect(controller.machine.bus?.frame == blank)
    #expect(lit.bytes[0] == 0x81 && blank.bytes[0] == 0)
}

@Test(arguments: processors)
func inputLoopIsIndependentOfRAMLayout(_ model: Processor) throws {
    let slots: [RAMModule?] = [nil, .m1K, .m4K, .m8K]
    var reference = ExecutionController(machine: try echo(model))
    let trace = reference.run(budget: 99, input: [.left,.right,.start])
    for a in slots {
        for b in slots where a != nil || b != nil {
            var controller = ExecutionController(machine: try echo(model, a: a, b: b))
            let actual = controller.run(budget: 99, input: [.left,.right,.start])
            #expect(actual == trace && controller.machine.attempts == 99)
            #expect(controller.machine.bus?.frame == reference.machine.bus?.frame)
            #expect(controller.machine.bus?.ram.allSatisfy { $0 == 0 } == true)
        }
    }
}
