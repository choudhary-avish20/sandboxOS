public struct ExecutionFault: Equatable, Sendable {
    public enum Reason: Error, Equatable {
        case bus(BusFault)
        case illegalOpcode(UInt8)
        case truncated(expected: Int)
        case badRegister(offset: Int, value: UInt8)
        case arithmetic(lhs: UInt8, rhs: UInt8)
    }

    public let pc: UInt16
    public let bytes: [UInt8]
    public let reason: Reason
}

public struct InstructionEvent: Equatable, Sendable {
    public let pc: UInt16
    public let bytes: [UInt8]
    public let cpu: CPUState
    public let state: Machine.State
}

enum Register: UInt8 { case r0, r1, r2, r3 }

extension CPUState {
    subscript(_ register: Register) -> UInt8 {
        get {
            switch register {
            case .r0: r0
            case .r1: r1
            case .r2: r2
            case .r3: r3
            }
        }
        set {
            switch register {
            case .r0: r0 = newValue
            case .r1: r1 = newValue
            case .r2: r2 = newValue
            case .r3: r3 = newValue
            }
        }
    }
}

enum Opcode: UInt8 {
    case ldi = 0x10, load, store, loadX, storeX
    case add = 0x20, sub, testI, or
    case jmp = 0x30, jz
    case halt = 0xFF

    var length: Int {
        switch self {
        case .halt: 1
        case .load, .store: 4
        case .loadX, .storeX: 5
        default: 3
        }
    }
}

extension Machine {
    /// One hardware attempt. Playground pause policy lives in ExecutionController.
    @discardableResult
    public mutating func step(input: K8Buttons = []) -> InstructionEvent? {
        guard state == .running, let processor = configuration.processor, bus != nil else { return nil }
        attempts &+= 1
        let pc = cpu.pc
        var bytes: [UInt8] = []
        do {
            try Self.execute(cpu: &cpu, bus: &bus!, processor: processor, input: input,
                             state: &state, bytes: &bytes)
        } catch {
            state = .faulted(ExecutionFault(pc: pc, bytes: bytes, reason: error))
        }
        return InstructionEvent(pc: pc, bytes: bytes, cpu: cpu, state: state)
    }

    private static func execute(cpu: inout CPUState, bus: inout MemoryBus,
                                processor: Processor, input: K8Buttons, state: inout State,
                                bytes: inout [UInt8]) throws(ExecutionFault.Reason) {
        bus.sample(input)
        let pc = Int(cpu.pc)
        let first: UInt8
        do { first = try bus.fetch(pc) } catch { throw .bus(error) }
        bytes.append(first)
        guard let op = Opcode(rawValue: first) else { throw .illegalOpcode(first) }
        for offset in 1..<op.length {
            do { bytes.append(try bus.fetch(pc + offset)) }
            catch { throw .truncated(expected: op.length) }
        }

        func register(_ offset: Int) throws(ExecutionFault.Reason) -> Register {
            guard let r = Register(rawValue: bytes[offset]) else {
                throw .badRegister(offset: offset, value: bytes[offset])
            }
            return r
        }
        func address(_ offset: Int) -> Int {
            Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
        }

        // All operands read the original CPU. A store is the final fallible action.
        var next = cpu
        next.pc &+= UInt16(op.length)
        switch op {
        case .halt:
            state = .halted
            return
        case .jmp, .jz:
            if op == .jmp || cpu.zero {
                let target = address(1)
                do { try bus.validateTarget(target) } catch { throw .bus(error) }
                next.pc = UInt16(target)
            }
        case .load, .loadX, .store, .storeX:
            let d = try register(1)
            let indexed = op == .loadX || op == .storeX
            let offset = indexed ? Int(cpu[try register(2)]) : 0
            let target = address(indexed ? 3 : 2) + offset
            do {
                if op == .load || op == .loadX {
                    next[d] = try bus.read(target)
                    next.zero = next[d] == 0
                } else {
                    try bus.write(cpu[d], at: target)
                }
            } catch { throw .bus(error) }
        case .ldi:
            let d = try register(1)
            next[d] = bytes[2]
            next.zero = bytes[2] == 0
        case .testI:
            next.zero = cpu[try register(1)] & bytes[2] == 0
        case .or, .add, .sub:
            let d = try register(1)
            let lhs = cpu[d]
            let rhs = cpu[try register(2)]
            if op == .or {
                next[d] = lhs | rhs
            } else {
                let (result, overflow) = op == .add
                    ? lhs.addingReportingOverflow(rhs) : lhs.subtractingReportingOverflow(rhs)
                if overflow && processor == .s8T { throw .arithmetic(lhs: lhs, rhs: rhs) }
                next[d] = result
                next.carry = overflow
            }
            next.zero = next[d] == 0
        }
        cpu = next
    }
}

/// Drives a powered machine by instruction budget. No wall-clock dependency.
public struct ExecutionController: Sendable {
    public private(set) var machine: Machine
    public var paused = false
    public static let maximumBatch = 256

    public init(machine: Machine) { self.machine = machine }

    public mutating func reset() throws(MachineError) { try machine.reset() }

    public mutating func step(input: K8Buttons = []) -> InstructionEvent? {
        paused ? machine.step(input: input) : nil
    }

    public mutating func run(budget: Int, input: K8Buttons = []) -> [InstructionEvent] {
        guard !paused, budget > 0 else { return [] }
        var trace: [InstructionEvent] = []
        for _ in 0..<min(budget, Self.maximumBatch) {
            guard let event = machine.step(input: input) else { break }
            trace.append(event)
            if event.state != .running { break }
        }
        return trace
    }
}
