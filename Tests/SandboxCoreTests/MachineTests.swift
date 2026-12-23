import Testing
@testable import SandboxCore

@Test func startupReportsAllMissingParts() {
    var config = MachineConfiguration()
    config.hasBoard = false
    config.processor = nil
    config.clock = nil
    config.slotA = nil
    config.hasDisplay = false
    config.hasInput = false
    config.hasReader = false
    var machine = Machine(configuration: config)
    #expect(throws: MachineError.missing([.reader])) { try machine.insert([0xFF]) }
    #expect(throws: MachineError.missing([
        .board, .processor, .clock, .ram, .display, .input, .reader, .cartridge
    ])) { try machine.powerOn() }
    #expect(machine.state == .off && machine.bus == nil)
}

@Test func cartridgeBoundariesAndPowerLock() throws {
    var machine = Machine()
    #expect(throws: MachineError.missing([.cartridge])) { try machine.powerOn() }
    try machine.insert([0xFE]) // An illegal opcode is still a valid image.
    for size in [0, 32769] {
        #expect(throws: MachineError.invalidImageSize(size)) {
            try machine.insert(Array(repeating: 0, count: size))
        }
        #expect(machine.cartridge == [0xFE])
    }
    try machine.powerOn()
    let bus = try #require(machine.bus)
    #expect(try bus.fetch(0x8000) == 0xFE)
    #expect(throws: BusFault.fetch(0x8001)) { try bus.fetch(0x8001) }
    #expect(throws: BusFault.badTarget(0x8001)) { try bus.validateTarget(0x8001) }
    #expect(throws: BusFault.dataAccess(0x8001)) { try bus.read(0x8001) }
    #expect(throws: MachineError.powered) { try machine.eject() }
    #expect(throws: MachineError.powered) { try machine.insert([0]) }
    machine.powerOff()
    try machine.eject()
    #expect(throws: MachineError.missing([.cartridge])) { try machine.reset() }
    #expect(machine.state == .off && machine.bus == nil)
}

@Test func deterministicReset() throws {
    for model in [Processor.s8, .s8T] {
        var config = MachineConfiguration()
        config.processor = model
        var machine = Machine(configuration: config)
        try machine.insert([0x10,0,1,0xFF])
        try machine.powerOn()
        let initial = try #require(machine.bus)
        #expect(initial.ram == [UInt8](repeating: 0, count: 4096))
        #expect(initial.framebuffer == [UInt8](repeating: 0, count: 512))
        #expect(initial.input.isEmpty)
        for state in [Machine.State.running, .halted, .faulted(ExecutionFault(pc: 0x8004, bytes: [], reason: .bus(.fetch(0x8004))))] {
            machine.cpu.r0 = 9
            machine.cpu.pc = 0x8003
            machine.cpu.carry = true
            machine.cpu.zero = true
            machine.attempts = 7
            try machine.bus?.write(1, at: 0)
            try machine.bus?.write(2, at: 0x4000)
            machine.bus?.sample([.up,.select])
            machine.state = state
            try machine.powerOn()
            #expect(machine.state == state && machine.attempts == 7)
            try machine.reset()
            #expect(machine.cpu == CPUState() && machine.cpu.pc == 0x8000)
            #expect(machine.state == .running && machine.attempts == 0)
            #expect(machine.bus == initial && machine.cartridge == initial.rom)
            #expect(machine.configuration == config)
        }
    }
}

@Test func allSlotPairs() throws {
    let modules: [RAMModule?] = [nil,.m1K,.m4K,.m8K]
    let sizes = [[0,1,4,8],[1,2,5,9],[4,5,8,12],[8,9,12,16]]
    for (i,a) in modules.enumerated() {
        for (j,b) in modules.enumerated() {
            var config = MachineConfiguration()
            config.slotA = a
            config.slotB = b
            let size = sizes[i][j] * 1024
            let split = sizes[i][0] * 1024
            #expect(config.ramA == 0..<split)
            #expect(config.ramB == split..<size)
            var machine = Machine(configuration: config)
            try machine.insert([0xFF])
            if size == 0 {
                #expect(throws: MachineError.missing([.ram])) { try machine.powerOn() }
                continue
            }
            try machine.powerOn()
            var bus = try #require(machine.bus)
            #expect(bus.ram.count == size)
            for address in 0..<size {
                try bus.write(address < split ? 0xAA : 0xBB, at: address)
            }
            #expect(bus.ram.prefix(split).allSatisfy { $0 == 0xAA })
            #expect(bus.ram.dropFirst(split).allSatisfy { $0 == 0xBB })
            #expect(try bus.read(size-1) == (b == nil ? 0xAA : 0xBB))
            if size < 0x4000 {
                #expect(throws: BusFault.dataAccess(size)) { try bus.read(size) }
                #expect(throws: BusFault.dataAccess(size)) { try bus.write(1, at: size) }
            }
            #expect(try bus.read(0x4000) == 0)
        }
    }
}

@Test func busPermissionsAndWideAddresses() throws {
    var machine = Machine()
    var image = [UInt8](repeating: 0, count: 32768)
    image[32767] = 0xAB
    try machine.insert(image)
    try machine.powerOn()
    var bus = try #require(machine.bus)
    bus.sample([.up,.select])
    #expect(try bus.read(0x4200) == 0x81)
    for address in [0x4000,0x41FF] {
        try bus.write(0x81, at: address)
        #expect(try bus.read(address) == 0x81)
    }
    #expect(try bus.fetch(0xFFFF) == 0xAB)
    #expect(try bus.read(0xFFFF) == 0xAB)
    try bus.validateTarget(0xFFFF)
    let before = bus
    for address in [-1,0x1000,0x3FFF,0x4201,0x7FFF,0x10000,0x100FE] {
        #expect(throws: BusFault.dataAccess(address)) { try bus.read(address) }
        #expect(throws: BusFault.dataAccess(address)) { try bus.write(1, at: address) }
    }
    for address in [0x4200,0x8000,0xFFFF] {
        #expect(throws: BusFault.dataAccess(address)) { try bus.write(1, at: address) }
    }
    for address in [0,0x4000,0x4200,0x7FFF,0x10000] {
        #expect(throws: BusFault.fetch(address)) { try bus.fetch(address) }
        #expect(throws: BusFault.badTarget(address)) { try bus.validateTarget(address) }
    }
    #expect(bus == before)
}
