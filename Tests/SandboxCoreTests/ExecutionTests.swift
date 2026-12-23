import Testing
@testable import SandboxCore

private func boot(_ model: Processor, _ bytes: [UInt8]) throws -> Machine {
    var config = MachineConfiguration()
    config.processor = model
    var machine = Machine(configuration: config)
    try machine.insert(bytes)
    try machine.powerOn()
    return machine
}

private let models: [Processor] = [.s8, .s8T]

@Test(arguments: models)
func calculationAndCountdown(_ model: Processor) throws {
    let calc: [UInt8] = [0x10,0,2, 0x10,1,3, 0x20,0,1, 0x12,0,0,0, 0x11,2,0,0, 0xFF]
    var engine = ExecutionController(machine: try boot(model, calc))
    let trace = engine.run(budget: 20)
    #expect(trace.map(\.pc) == [0x8000,0x8003,0x8006,0x8009,0x800D,0x8011])
    #expect(trace.flatMap(\.bytes) == calc)
    #expect(engine.machine.cpu.r2 == 5 && engine.machine.bus?.ram[0] == 5)
    #expect(engine.machine.state == .halted && engine.machine.cpu.pc == 0x8011)
    #expect(engine.run(budget: 1).isEmpty && engine.machine.attempts == 6)
    try engine.reset()
    #expect(engine.run(budget: 20) == trace)

    let loop: [UInt8] = [0x10,0,2, 0x10,1,1, 0x21,0,1, 0x31,15,128, 0x30,6,128, 0xFF]
    engine = ExecutionController(machine: try boot(model, loop))
    let steps = engine.run(budget: 20)
    #expect(steps.map(\.pc) == [0x8000,0x8003,0x8006,0x8009,0x800C,0x8006,0x8009,0x800F])
    #expect(engine.machine.cpu.zero && !engine.machine.cpu.carry && engine.machine.state == .halted)
}

@Test(arguments: models)
func indexedAndLogic(_ model: Processor) throws {
    var m = try boot(model, [0x22,0,1, 0x23,0,1, 0x14,0,1,255,64, 0x13,1,1,255,64])
    m.cpu.r0 = 128
    m.cpu.r1 = 1
    m.cpu.carry = true
    m.step()
    #expect(m.cpu.zero && m.cpu.carry && m.cpu.r0 == 128)
    m.step()
    #expect(!m.cpu.zero && m.cpu.carry && m.cpu.r0 == 129)
    m.step()
    #expect(m.bus?.framebuffer[256] == 129 && m.cpu.carry && !m.cpu.zero)
    m.step()
    #expect(m.cpu.r1 == 129 && m.cpu.pc == 0x8010 && m.cpu.carry && !m.cpu.zero)
}

@Test(arguments: models)
func arithmeticBoundaries(_ model: Processor) throws {
    let values: [UInt8] = [0,1,127,128,254,255]
    for op: UInt8 in [0x20,0x21] {
        for a in values {
            for b in values {
                let bytes = [op,0,1] as [UInt8]
                var m = try boot(model, bytes)
                m.cpu.r0 = a
                m.cpu.r1 = b
                m.cpu.zero = true
                m.cpu.carry = true
                let result = op == 0x20 ? Int(a) + Int(b) : Int(a) - Int(b)
                let overflow = !(0...255).contains(result)
                let old = m.cpu
                m.step()
                if overflow && model == .s8T {
                    let fault = ExecutionFault(pc: 0x8000, bytes: bytes, reason: .arithmetic(lhs: a, rhs: b))
                    #expect(m.state == .faulted(fault) && m.cpu == old)
                } else {
                    #expect(m.state == .running && m.cpu.pc == 0x8003)
                    #expect(m.cpu.r0 == UInt8(truncatingIfNeeded: result))
                    #expect(m.cpu.zero == (m.cpu.r0 == 0) && m.cpu.carry == overflow)
                }
            }
        }
    }
    var same = try boot(model, [0x21,2,2])
    same.cpu.r2 = 128
    same.step()
    #expect(same.cpu.r2 == 0 && same.cpu.zero && !same.cpu.carry)
}

@Test(arguments: models)
func preciseFaults(_ model: Processor) throws {
    let cases: [([UInt8], ExecutionFault.Reason)] = [
        ([0xFE], .illegalOpcode(0xFE)),
        ([0x13,4,5,0], .truncated(expected: 5)),
        ([0x13,4,5,0,0], .badRegister(offset: 1, value: 4)),
        ([0x23,0,5], .badRegister(offset: 2, value: 5)),
        ([0x31,0,64], .bus(.badTarget(0x4000))),
        ([0x11,0,0,16], .bus(.dataAccess(0x1000))),
        ([0x12,0,0,128], .bus(.dataAccess(0x8000))),
        ([0x12,0,0,66], .bus(.dataAccess(0x4200))),
        ([0x13,0,1,255,255], .bus(.dataAccess(65536))),
        ([0x14,0,1,255,255], .bus(.dataAccess(65536)))
    ]
    for (bytes, reason) in cases {
        var m = try boot(model, bytes)
        m.cpu.zero = true
        m.cpu.carry = true
        m.cpu.r0 = 0xA5
        m.cpu.r1 = 1
        let old = m
        m.step()
        #expect(m.state == .faulted(ExecutionFault(pc: 0x8000, bytes: bytes, reason: reason)))
        #expect(m.cpu == old.cpu && m.bus == old.bus)
        #expect(m.step() == nil && m.attempts == 1)
        try m.reset()
        #expect(m.state == .running && m.attempts == 0)
    }
}

@Test(arguments: models)
func branchAndFetch(_ model: Processor) throws {
    var m = try boot(model,[0x31,0,64])
    m.step()
    #expect(m.cpu.pc == 0x8003 && m.state == .running)
    m.step()
    #expect(m.state == .faulted(ExecutionFault(pc: 0x8003, bytes: [], reason: .bus(.fetch(0x8003)))))
    m = try boot(model,[0x30,1,128])
    m.step()
    m.step()
    #expect(m.state == .faulted(ExecutionFault(pc: 0x8001, bytes: [1], reason: .illegalOpcode(1))))
    var image = [UInt8](repeating: 0, count: 32768)
    image.replaceSubrange(32765..., with: [0x10,0,0xA5])
    m = try boot(model,image)
    m.cpu.pc = 0xFFFD
    m.step()
    #expect(m.cpu.pc == 0 && m.cpu.r0 == 0xA5)
    m.step()
    #expect(m.state == .faulted(ExecutionFault(pc: 0, bytes: [], reason: .bus(.fetch(0)))))
}

@Test(arguments: models)
func pausedInputAndBudget(_ model: Processor) throws {
    let program: [UInt8] = [0x11,0,0,66, 0x12,0,0,64, 0x30,0,128]
    var c = ExecutionController(machine: try boot(model, program))
    #expect(c.step() == nil)
    c.paused = true
    #expect(c.run(budget: 10).isEmpty)
    _ = c.step(input: [.select,.up])
    _ = c.step()
    #expect(c.machine.bus?.framebuffer[0] == 0x81 && c.machine.attempts == 2)
    try c.reset()
    #expect(c.paused && c.machine.attempts == 0)
    c.paused = false
    #expect(c.run(budget: -1).isEmpty)
    #expect(c.run(budget: Int.max).count == 256)
    #expect(c.machine.attempts == 256 && c.machine.state == .running)
}

@Test(arguments: models)
func reservedOpcodesAndAllShortPrefixes(_ model: Processor) throws {
    // Independent of Opcode.length. Invalid operand bytes must not outrank truncation.
    let lengths: [UInt8: Int] = [
        0x10:3, 0x11:4, 0x12:4, 0x13:5, 0x14:5, 0x20:3,
        0x21:3, 0x22:3, 0x23:3, 0x30:3, 0x31:3, 0xFF:1
    ]
    for opcode in UInt8.min...UInt8.max {
        let length = lengths[opcode]
        for count in 1..<(length ?? 2) {
            let bytes = [opcode] + Array(repeating: UInt8.max, count: count - 1)
            var machine = try boot(model, bytes)
            let reason = length.map { ExecutionFault.Reason.truncated(expected: $0) }
                ?? .illegalOpcode(opcode)
            let before = machine
            machine.step()
            #expect(machine.state == .faulted(ExecutionFault(pc: 0x8000, bytes: bytes, reason: reason)))
            #expect(machine.cpu == before.cpu && machine.bus == before.bus)
        }
    }
}
