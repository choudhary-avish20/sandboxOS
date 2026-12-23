public enum BusFault: Error, Equatable {
    case dataAccess(Int)
    case fetch(Int)
    case badTarget(Int)
}

/// MB-1 byte bus. Int preserves the full effective address until validation.
public struct MemoryBus: Equatable, Sendable {
    public private(set) var ram: [UInt8]
    public private(set) var framebuffer = [UInt8](repeating: 0, count: D64Frame.byteCount)
    public private(set) var input = K8Buttons()
    public let rom: [UInt8]

    init(ramSize: Int, rom: [UInt8]) {
        ram = Array(repeating: 0, count: ramSize)
        self.rom = rom
    }

    mutating func sample(_ buttons: K8Buttons) {
        input = buttons
    }

    private func containsROM(_ address: Int) -> Bool {
        (0x8000..<(0x8000 + rom.count)).contains(address)
    }

    public func fetch(_ address: Int) throws(BusFault) -> UInt8 {
        guard containsROM(address) else { throw .fetch(address) }
        return rom[address - 0x8000]
    }

    public func validateTarget(_ address: Int) throws(BusFault) {
        guard containsROM(address) else { throw .badTarget(address) }
    }

    public func read(_ address: Int) throws(BusFault) -> UInt8 {
        switch address {
        case ram.indices: return ram[address]
        case D64Frame.addresses: return framebuffer[address - D64Frame.addresses.lowerBound]
        case 0x4200: return input.rawValue
        default:
            guard containsROM(address) else { throw .dataAccess(address) }
            return rom[address - 0x8000]
        }
    }

    mutating func write(_ value: UInt8, at address: Int) throws(BusFault) {
        switch address {
        case ram.indices: ram[address] = value
        case D64Frame.addresses: framebuffer[address - D64Frame.addresses.lowerBound] = value
        default: throw .dataAccess(address)
        }
    }
}
