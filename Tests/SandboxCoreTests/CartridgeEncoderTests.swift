import Testing
@testable import SandboxCore

@Test func gardenGoldenImage() throws {
    var rom = CartridgeEncoder()
    rom.ldi(.r0, 0xFE)
    rom.ldi(.r1, 1)
    try rom.label("grow")
    rom.add(.r0, .r1)
    rom.store(.r0, .literal(0))
    rom.jz(.label("done"))
    rom.jmp(.label("grow"))
    try rom.label("done")
    rom.halt()
    let golden: [UInt8] = [
        0x10,0,0xFE, 0x10,1,1, 0x20,0,1, 0x12,0,0,0,
        0x31,0x13,0x80, 0x30,6,0x80, 0xFF
    ]
    #expect(try rom.image() == golden)
    for model in [Processor.s8, .s8T] {
        var config = MachineConfiguration()
        config.processor = model
        var m = Machine(configuration: config)
        try m.insert(rom.image())
        try m.powerOn()
        var controller = ExecutionController(machine: m)
        let trace = controller.run(budget: 20)
        let result = controller.machine
        if model == .s8 {
            #expect(result.state == .halted && result.cpu.pc == 0x8013)
            #expect(trace.count == 10 && result.bus?.ram[0] == 0)
            #expect(result.cpu.zero && result.cpu.carry)
        } else {
            let fault = ExecutionFault(pc: 0x8006, bytes: [0x20,0,1], reason: .arithmetic(lhs: 255, rhs: 1))
            #expect(result.state == .faulted(fault) && result.cpu.pc == 0x8006)
            #expect(trace.count == 7 && result.bus?.ram[0] == 255)
            #expect(result.cpu.r0 == 255 && !result.cpu.zero && !result.cpu.carry)
        }
    }
}

@Test func tableAndRegisterEncodings() throws {
    var rom = CartridgeEncoder()
    rom.load(.r0, .label("table"))
    rom.loadX(.r2, .r1, .label("table"))
    rom.storeX(.r2, .r3, .literal(0x41FE))
    rom.testI(.r2, 0x80)
    rom.or(.r0, .r2)
    rom.sub(.r3, .r1)
    rom.halt()
    try rom.label("table")
    rom.data([0x81])
    let expected: [UInt8] = [
        0x11,0,24,128, 0x13,2,1,24,128, 0x14,2,3,254,65,
        0x22,2,128, 0x23,0,2, 0x21,3,1, 0xFF,0x81
    ]
    #expect(try rom.image() == expected)
}

@Test func encoderRejectsInvalidLayout() throws {
    typealias Failure = CartridgeEncoder.Failure
    var rom = CartridgeEncoder()
    #expect(throws: Failure.invalidSize(0)) { try rom.image() }
    rom.jmp(.label("end"))
    #expect(throws: Failure.unresolved("end", offset: 1)) { try rom.image() }
    rom.data(Array(repeating: 0, count: 32764))
    try rom.label("end")
    #expect(throws: Failure.duplicate("end", offset: 32767)) { try rom.label("end") }
    #expect(throws: Failure.outsideImage("end", offset: 1)) { try rom.image() }
    rom.halt()
    let full = try rom.image()
    #expect(full.count == 32768 && Array(full.prefix(3)) == [0x30,255,255])
    rom.halt()
    #expect(throws: Failure.invalidSize(32769)) { try rom.image() }
}
