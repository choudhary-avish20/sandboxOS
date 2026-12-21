// Phase 0 only. Run with swift S8.swift
func hex<T: BinaryInteger>(_ value: T, _ width: Int = 2) -> String {
    let digits = String(value, radix: 16, uppercase: true)
    return String(repeating: "0", count: max(0, width - digits.count)) + digits
}

enum Model: String { case wrap = "S8", trap = "S8-T" }
enum Op: UInt8 {
    case ldi = 0x10, load = 0x11, store = 0x12, add = 0x20, sub = 0x21
    case jmp = 0x30, jz = 0x31, halt = 0xFF
    var length: Int {
        switch self {
        case .halt: return 1
        case .load, .store: return 4
        default: return 3
        }
    }
}

struct CPU {
    let model: Model
    let rom: [UInt8]
    var ram = [UInt8](repeating: 0, count: 256)
    var r = [UInt8](repeating: 0, count: 4)
    var pc: UInt16 = 0x8000
    var z = false, c = false
    var stop: String?

    init(_ model: Model, _ image: [UInt8]) {
        precondition((1...32768).contains(image.count))
        self.model = model
        rom = image
    }

    mutating func reset() { self = CPU(model, rom) }

    func inROM(_ address: Int) -> Bool { rom.indices.contains(address - 0x8000) }

    mutating func step() -> String {
        precondition(stop == nil)
        let start = Int(pc) - 0x8000
        let op = rom.indices.contains(start) ? Op(rawValue: rom[start]) : nil
        let bytes = rom.indices.contains(start) ? Array(rom[start...].prefix(op?.length ?? 1)) : []
        let before = hex(pc, 4)
        let effect = execute(op, bytes)
        let raw = bytes.map { hex($0) }.joined(separator: " ")
        let regs = r.map { hex($0) }.joined(separator: " ")
        return "\(before) [\(raw)] -> \(hex(pc, 4)) | \(regs) | \(z ? 1 : 0)\(c ? 1 : 0) | \(effect) | \(stop ?? "running")"
    }

    mutating func fault(_ reason: String) -> String {
        stop = reason
        return "-"
    }

    mutating func execute(_ op: Op?, _ bytes: [UInt8]) -> String {
        guard let op else { return fault(bytes.isEmpty ? "Fetch" : "IllegalOpcode") }
        guard bytes.count == op.length else { return fault("Truncated") }
        if op == .halt { stop = "HALT"; return "-" }
        let a = Int(bytes[bytes.count - 2]) | (Int(bytes.last!) << 8)
        let next = pc &+ UInt16(op.length)
        if op == .jmp || op == .jz {
            if op == .jmp || z {
                guard inROM(a) else { return fault("BadTarget " + hex(a, 4)) }
                pc = UInt16(a)
            } else { pc = next }
            return "-"
        }

        let d = Int(bytes[1]), s = Int(bytes[2])
        guard r.indices.contains(d) else { return fault("BadRegister") }
        switch op {
        case .ldi: r[d] = bytes[2]
        case .load:
            if ram.indices.contains(a) { r[d] = ram[a] }
            else if inROM(a) { r[d] = rom[a - 0x8000] }
            else { return fault("DataAccess " + hex(a, 4)) }
        case .store:
            guard ram.indices.contains(a) else { return fault("DataAccess " + hex(a, 4)) }
            ram[a] = r[d]
            pc = next
            return hex(a, 4) + "=" + hex(r[d])
        case .add, .sub:
            guard r.indices.contains(s) else { return fault("BadRegister") }
            let (result, overflow) = op == .add
                ? r[d].addingReportingOverflow(r[s])
                : r[d].subtractingReportingOverflow(r[s])
            if overflow && model == .trap { return fault("Arithmetic") }
            r[d] = result
            c = overflow
        case .jmp, .jz, .halt: preconditionFailure("handled above")
        }
        z = r[d] == 0
        pc = next
        return "-"
    }
}

func run(_ cpu: inout CPU, _ expectedPCs: [UInt16], _ reason: String) -> [String] {
    var lines: [String] = []
    for expected in expectedPCs {
        let before = cpu
        lines.append(cpu.step())
        precondition(cpu.pc == expected)
        if cpu.stop != nil {
            precondition(cpu.pc == before.pc && cpu.r == before.r && cpu.ram == before.ram)
            precondition(cpu.z == before.z && cpu.c == before.c)
        }
    }
    precondition(cpu.stop == reason, "Expected " + reason + " in " + lines.joined(separator: " "))
    return lines
}

func show(_ name: String, _ lines: [String]) {
    print("\n" + name)
    print(lines.joined(separator: "\n"))
}

print("PC [bytes] -> next PC | R0 R1 R2 R3 | ZC | write | state")
var calc = CPU(.wrap, [0x10,0,2, 0x10,1,3, 0x20,0,1, 0x12,0,0,0, 0x11,2,0,0, 0xFF])
let path: [UInt16] = [0x8003,0x8006,0x8009,0x800D,0x8011,0x8011]
let first = run(&calc, path, "HALT")
precondition(calc.r == [5,3,5,0] && calc.ram[0] == 5 && !calc.z && !calc.c)
calc.reset()
precondition(calc.ram.allSatisfy { $0 == 0 } && calc.r == [0,0,0,0] && calc.pc == 0x8000)
let replay = run(&calc, path, "HALT")
precondition(first == replay)
show("1 Calculation (reset replay identical)", first)

var loop = CPU(.wrap, [0x10,0,2, 0x10,1,1, 0x21,0,1, 0x31,15,128, 0x30,6,128, 0xFF])
show("2 Countdown", run(&loop, [0x8003,0x8006,0x8009,0x800C,0x8006,0x8009,0x800F,0x800F], "HALT"))
precondition(loop.r == [0,1,0,0] && loop.z && !loop.c)

for add in [true, false] {
    let initial: UInt8 = add ? 255 : 0
    let image: [UInt8] = [0x10,0,initial, 0x10,1,1, add ? 0x20 : 0x21,0,1, 0xFF]
    for model in [Model.wrap, .trap] {
        var cpu = CPU(model, image)
        let trap = model == .trap
        let lines = run(&cpu, trap ? [0x8003,0x8006,0x8006] : [0x8003,0x8006,0x8009,0x8009],
                        trap ? "Arithmetic" : "HALT")
        precondition(cpu.r[0] == (trap ? initial : (add ? 0 : 255)))
        precondition(cpu.c == !trap && cpu.z == (add && !trap))
        show("3 " + (add ? "Overflow " : "Borrow ") + model.rawValue, lines)
    }
}

var boundary = CPU(.wrap, [0x10,1,0xA5, 0x12,1,255,0, 0x11,2,255,0, 0x11,2,0,1])
show("4 RAM boundary", run(&boundary, [0x8003,0x8007,0x800B,0x800B], "DataAccess 0100"))
precondition(boundary.ram[255] == 0xA5 && boundary.r[2] == 0xA5)

for (image, reason): ([UInt8], String) in [
    ([0xFE], "IllegalOpcode"), ([0x11,0,0], "Truncated"), ([0x10,4,0], "BadRegister"),
    ([0x20,0,4], "BadRegister"), ([0x30,0,64], "BadTarget 4000"),
    ([0x12,0,0,128], "DataAccess 8000"), ([0x12,0,0,1], "DataAccess 0100")
] {
    var cpu = CPU(.wrap, image)
    _ = run(&cpu, [0x8000], reason)
}
var fallthroughCPU = CPU(.wrap, [0x31,0,64])
_ = run(&fallthroughCPU, [0x8003,0x8003], "Fetch")
print("\nPASS 4 roadmap cases, reset replay and 8 additional fault checks")
