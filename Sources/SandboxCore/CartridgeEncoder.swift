/// Internal authoring helper. Only the resolved bytes reach the machine.
struct CartridgeEncoder {
    enum Address { case literal(UInt16), label(String) }
    enum Failure: Error, Equatable {
        case invalidSize(Int)
        case duplicate(String, offset: Int)
        case unresolved(String, offset: Int)
        case outsideImage(String, offset: Int)
    }

    private var bytes: [UInt8] = []
    private var labels: [String: Int] = [:]
    private var references: [(name: String, offset: Int)] = []

    mutating func label(_ name: String) throws(Failure) {
        guard labels[name] == nil else { throw .duplicate(name, offset: bytes.count) }
        labels[name] = bytes.count
    }

    mutating func data(_ values: [UInt8]) { bytes += values }

    private mutating func address(_ operand: Address) {
        switch operand {
        case .literal(let value):
            bytes += [UInt8(truncatingIfNeeded: value), UInt8(value >> 8)]
        case .label(let name):
            references.append((name, bytes.count))
            bytes += [0, 0]
        }
    }

    mutating func ldi(_ d: Register, _ value: UInt8) { bytes += [Opcode.ldi.rawValue, d.rawValue, value] }
    mutating func testI(_ d: Register, _ mask: UInt8) { bytes += [Opcode.testI.rawValue, d.rawValue, mask] }
    mutating func add(_ d: Register, _ s: Register) { bytes += [Opcode.add.rawValue, d.rawValue, s.rawValue] }
    mutating func sub(_ d: Register, _ s: Register) { bytes += [Opcode.sub.rawValue, d.rawValue, s.rawValue] }
    mutating func or(_ d: Register, _ s: Register) { bytes += [Opcode.or.rawValue, d.rawValue, s.rawValue] }
    mutating func halt() { bytes.append(Opcode.halt.rawValue) }

    mutating func load(_ d: Register, _ source: Address) {
        bytes += [Opcode.load.rawValue, d.rawValue]
        address(source)
    }

    mutating func store(_ s: Register, _ destination: Address) {
        bytes += [Opcode.store.rawValue, s.rawValue]
        address(destination)
    }

    mutating func loadX(_ d: Register, _ index: Register, _ base: Address) {
        bytes += [Opcode.loadX.rawValue, d.rawValue, index.rawValue]
        address(base)
    }

    mutating func storeX(_ s: Register, _ index: Register, _ base: Address) {
        bytes += [Opcode.storeX.rawValue, s.rawValue, index.rawValue]
        address(base)
    }

    mutating func jmp(_ target: Address) {
        bytes.append(Opcode.jmp.rawValue)
        address(target)
    }

    mutating func jz(_ target: Address) {
        bytes.append(Opcode.jz.rawValue)
        address(target)
    }

    func image() throws(Failure) -> [UInt8] {
        guard (1...32768).contains(bytes.count) else { throw .invalidSize(bytes.count) }
        var result = bytes
        for (name, offset) in references {
            guard let target = labels[name] else { throw .unresolved(name, offset: offset) }
            guard result.indices.contains(target) else { throw .outsideImage(name, offset: offset) }
            let value = 0x8000 + target
            result[offset] = UInt8(truncatingIfNeeded: value)
            result[offset + 1] = UInt8(value >> 8)
        }
        return result
    }
}
