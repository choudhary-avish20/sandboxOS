public enum Processor: Sendable { case s8, s8T }
public enum MachineClock: Int, Sendable, CaseIterable {
    case c1 = 500, c2 = 1_000, c4 = 2_000
}
public enum RAMModule: Int, Sendable, CaseIterable {
    case m1K = 1024, m4K = 4096, m8K = 8192
}

/// Connected parts only. An empty CR1 is distinct from a disconnected reader.
public struct MachineConfiguration: Equatable, Sendable {
    public var hasBoard = true
    public var processor: Processor? = .s8
    public var clock: MachineClock? = .c2
    public var slotA: RAMModule? = .m4K
    public var slotB: RAMModule?
    public var hasDisplay = true
    public var hasInput = true
    public var hasReader = true

    public init() {}

    public var ramA: Range<Int> { 0..<(slotA?.rawValue ?? 0) }
    public var ramB: Range<Int> {
        ramA.upperBound..<(ramA.upperBound + (slotB?.rawValue ?? 0))
    }
    public var ramSize: Int { ramB.upperBound }
}

public struct CPUState: Equatable, Sendable {
    public internal(set) var r0: UInt8 = 0
    public internal(set) var r1: UInt8 = 0
    public internal(set) var r2: UInt8 = 0
    public internal(set) var r3: UInt8 = 0
    public internal(set) var pc: UInt16 = 0x8000
    public internal(set) var zero = false
    public internal(set) var carry = false
}

public enum StartupIssue: Equatable, Sendable {
    case board, processor, clock, ram, display, input, reader, cartridge
}

public enum MachineError: Error, Equatable {
    case powered
    case invalidImageSize(Int)
    case missing([StartupIssue])
}

public struct Machine: Sendable {
    public enum State: Equatable, Sendable {
        case off, running, halted, faulted(ExecutionFault)
    }

    public let configuration: MachineConfiguration
    public private(set) var cartridge: [UInt8]?
    public internal(set) var state: State = .off
    public internal(set) var cpu = CPUState()
    public internal(set) var attempts: UInt64 = 0
    public internal(set) var bus: MemoryBus?

    public init(configuration: MachineConfiguration = MachineConfiguration()) {
        self.configuration = configuration
    }

    /// Validate before replacing the previous image. Instructions decode on execution.
    public mutating func insert(_ image: [UInt8]) throws(MachineError) {
        guard state == .off else { throw .powered }
        guard configuration.hasReader else { throw .missing([.reader]) }
        guard (1...0x8000).contains(image.count) else { throw .invalidImageSize(image.count) }
        cartridge = image
    }

    public mutating func eject() throws(MachineError) {
        guard state == .off else { throw .powered }
        cartridge = nil
    }

    public mutating func powerOn() throws(MachineError) {
        guard state == .off else { return }
        var issues: [StartupIssue] = []
        if !configuration.hasBoard { issues.append(.board) }
        if configuration.processor == nil { issues.append(.processor) }
        if configuration.clock == nil { issues.append(.clock) }
        if configuration.ramSize == 0 { issues.append(.ram) }
        if !configuration.hasDisplay { issues.append(.display) }
        if !configuration.hasInput { issues.append(.input) }
        if !configuration.hasReader { issues.append(.reader) }
        if cartridge == nil { issues.append(.cartridge) }
        guard issues.isEmpty, let cartridge else { throw .missing(issues) }
        bus = MemoryBus(ramSize: configuration.ramSize, rom: cartridge)
        state = .running
    }

    public mutating func powerOff() {
        bus = nil
        cpu = CPUState()
        attempts = 0
        state = .off
    }

    public mutating func reset() throws(MachineError) {
        powerOff()
        try powerOn()
    }
}
