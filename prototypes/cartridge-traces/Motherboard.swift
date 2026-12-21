
// MB-1 reference fixture. A missing module has zero capacity.
enum Module: Int, CaseIterable {
    case empty = 0, m1 = 1024, m4 = 4096, m8 = 8192
}

struct BoardFixture {
    let a: Module
    let b: Module
    var slotA: Range<Int> { 0..<a.rawValue }
    var slotB: Range<Int> { slotA.upperBound..<(slotA.upperBound + b.rawValue) }

    func boot(_ image: [UInt8], model: Model) -> PaintProbe? {
        guard slotB.upperBound > 0, (1...32768).contains(image.count) else { return nil }
        var probe = PaintProbe(cpu: CPU(model, image))
        probe.cpu.ram = Array(repeating: 0, count: slotB.upperBound)
        return probe
    }
}

// Each page has one STOREX and LOADX. R1 selects the low byte.
// Reset PC and clear the stop between attempts to isolate denied accesses.
var busImage = [UInt8]()
for page in UInt8.min...UInt8.max {
    busImage += [0x14,0,1,0,page, 0x13,0,1,0,page]
}
busImage += Array(repeating: 0xFF, count: 32768 - busImage.count)

func checkBus(_ board: BoardFixture, _ model: Model) {
    let size = board.a.rawValue + board.b.rawValue
    guard var p = board.boot(busImage, model: model) else {
        precondition(size == 0)
        return
    }
    precondition(size > 0 && p.cpu.ram.count == size)
    precondition(p.cpu.pc == 0x8000 && p.cpu.r == [0,0,0,0] && !p.cpu.z && !p.cpu.c)
    precondition(p.cpu.ram.allSatisfy { $0 == 0 } && p.pixels.allSatisfy { $0 == 0 } && p.buttons == 0)
    p.buttons = 0x81
    for address in 0...0xFFFF {
        let pc = UInt16(0x8000 + (address / 256) * 10)
        let value: UInt8
        switch address {
        case board.slotA: value = 0xAA
        case board.slotB: value = 0xBB
        default: value = 0xCC
        }
        let writable = address < size || (0x4000..<0x4200).contains(address)
        let readable = writable || address == 0x4200 || address >= 0x8000
        let fault = "DataAccess " + hex(address,4)
        p.cpu.pc = pc
        p.cpu.stop = nil
        p.cpu.r[0] = value
        p.cpu.r[1] = UInt8(truncatingIfNeeded: address)
        p.step()
        precondition(p.cpu.stop == (writable ? nil : fault))
        precondition(p.cpu.pc == (writable ? pc + 5 : pc))
        p.cpu.pc = pc + 5
        p.cpu.stop = nil
        p.cpu.r[0] = 0x55
        p.step()
        precondition(p.cpu.stop == (readable ? nil : fault))
        let expected = address >= 0x8000 ? busImage[address-0x8000] :
            address == 0x4200 ? 0x81 : writable ? value : 0x55
        precondition(p.cpu.r[0] == expected && p.cpu.pc == (readable ? pc + 10 : pc + 5))
        precondition(p.cpu.inROM(address) == (address >= 0x8000))
    }
    precondition(p.cpu.ram.prefix(board.a.rawValue).allSatisfy { $0 == 0xAA })
    precondition(p.cpu.ram.suffix(board.b.rawValue).allSatisfy { $0 == 0xBB })
    precondition(p.pixels.allSatisfy { $0 == 0xCC })
    precondition(p.cpu.rom == busImage && p.buttons == 0x81)
}

// Independent end-address vectors in specification table order.
let lastAddress = [
    [-1, 0x03FF, 0x0FFF, 0x1FFF],
    [0x03FF, 0x07FF, 0x13FF, 0x23FF],
    [0x0FFF, 0x13FF, 0x1FFF, 0x2FFF],
    [0x1FFF, 0x23FF, 0x2FFF, 0x3FFF]
]
for model in [Model.wrap, .trap] {
    for (row, a) in Module.allCases.enumerated() {
        for (column, b) in Module.allCases.enumerated() {
            let layout = BoardFixture(a: a, b: b)
            precondition(layout.slotB.upperBound == lastAddress[row][column] + 1)
            checkBus(layout, model)
        }
    }
    let board = BoardFixture(a: .empty, b: .m1)
    precondition(board.boot([], model: model) == nil)
    precondition(board.boot(busImage + [0], model: model) == nil)
    var tiny = board.boot([0xFF], model: model)!
    tiny.step()
    precondition(tiny.cpu.stop == "HALT" && !tiny.cpu.inROM(0x8001))
    var short = board.boot([0x11,0,4,0x80], model: model)!
    short.step()
    precondition(short.cpu.stop == "DataAccess 8004")
    // Replay the input-to-pixel hand trace. Release after LOAD, before STORE.
    var io = board.boot([0x11,0,0,0x42, 0x12,0,0,0x40, 0x30,0,0x80], model: model)!
    for sample: UInt8 in [0,0x81,0] {
        io.buttons = sample
        io.step()
        io.buttons = 0
        io.step()
        io.step()
        precondition(io.pixels[0] == sample && io.cpu.pc == 0x8000 && io.cpu.z == (sample == 0))
    }
    print("PASS", model.rawValue, "16 slot configurations, full address sweep on 15 bootable layouts, ROM bounds and K8 to D64")
}
