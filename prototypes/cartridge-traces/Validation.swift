
// All checks execute guest bytes. Limit each program to catch runaway branches.
extension PaintProbe {
    mutating func finish() {
        for _ in 0..<32 where cpu.stop == nil { step() }
        precondition(cpu.stop == "HALT", "Unexpected stop at " + hex(cpu.pc,4))
    }
}

for model in [Model.wrap, .trap] {
    // R0 = coordinate. R1 = unit step. R2 = K8 sample. Opposites cancel.
    let steer: [UInt8] = [
        0x11,2,0,0x42,             // 00
        0x22,2,1, 0x31,0x1D,0x80, // 04 no Up -> Down path
        0x22,2,2, 0x31,0x13,0x80, // 0A Down too?
        0x30,0x2F,0x80,           // 10 cancel
        0x22,0,0xFF, 0x31,0x2F,0x80, // 13 guard zero
        0x21,0,1, 0xFF,           // 19 decrement
        0x22,2,2, 0x31,0x2F,0x80, // 1D
        0x20,0,1, 0x22,0,0x40, 0x31,0x2F,0x80,
        0x21,0,1, 0xFF
    ]
    for axis in [0,2] {
        var code = steer
        for i in [6,12,31] { code[i] <<= axis }
        for coordinate in 0..<64 {
            for sample in UInt8.min...UInt8.max {
                var p = PaintProbe(cpu: CPU(model, code), buttons: sample)
                p.cpu.r = [UInt8(coordinate),1,0,0]
                p.finish()
                let pair = (sample >> axis) & 3
                let delta = pair == 1 ? -1 : pair == 2 ? 1 : 0
                precondition(p.cpu.r[0] == UInt8(max(0,min(63,coordinate + delta))))
                precondition(p.cpu.r[2] == sample)
            }
        }
    }

    // OR guarantees the bit is set before SUB, so erasing cannot borrow.
    for value in UInt8.min...UInt8.max {
        for bit in 0..<8 {
            let mask: UInt8 = 1 << bit
            var p = PaintProbe(cpu: CPU(model,[0x23,0,1, 0x21,0,1, 0xFF]))
            p.cpu.r = [value,mask,0,0]
            p.finish()
            precondition(p.cpu.r[0] == value & ~mask && !p.cpu.c)
        }
    }

    // R0=x, R1=y. ROM tables at 8100, 8140, 8180 supply row, column and mask.
    var draw: [UInt8] = [
        0x13,2,1,0,0x81, 0x13,3,0,0x40,0x81, 0x20,2,3,
        0x13,3,0,0x80,0x81, 0x22,1,0x20, 0x31,0x26,0x80,
        0x13,0,2,0,0x41, 0x23,0,3, 0x14,0,2,0,0x41, 0xFF,
        0x13,0,2,0,0x40, 0x23,0,3, 0x14,0,2,0,0x40, 0xFF
    ]
    draw += Array(repeating: 0, count: 256 - draw.count)
    draw += (0..<64).map { UInt8(($0 % 32) * 8) }
    draw += (0..<64).map { UInt8($0 / 8) }
    draw += (0..<64).map { UInt8(128 >> ($0 % 8)) }
    for n in 0..<4096 {
        var p = PaintProbe(cpu: CPU(model,draw))
        p.cpu.r = [UInt8(n%64),UInt8(n/64),0,0]
        p.finish()
        precondition(p.pixels[n/8] == 0x80 >> (n%8))
        precondition(p.pixels.filter { $0 != 0 }.count == 1)
    }
    let faults: [([UInt8],String)] = [
        ([0x13,4,0,0,0],"BadRegister"), ([0x14,0,4,0,0],"BadRegister"),
        ([0x22,4,1],"BadRegister"), ([0x23,0,4],"BadRegister"),
        ([0x13,4,4,0],"Truncated"), ([0x14,0,0],"Truncated"),
        ([0x22,0],"Truncated"), ([0x23,0],"Truncated"),
        ([0x13,0,1,255,255],"DataAccess 10000"),
        ([0x14,0,1,255,255],"DataAccess 10000"),
        ([0x14,0,1,255,0x7F],"DataAccess 8000"),
        ([0x14,0,1,255,0x41],"DataAccess 4200"),
        ([0x13,0,1,0,0x42],"DataAccess 4201"),
        ([0x13,0,1,4,0x80],"DataAccess 8005")
    ]
    for (bytes, reason) in faults {
        var p = PaintProbe(cpu: CPU(model,bytes))
        p.cpu.r = [0xA5,1,0,0]
        p.cpu.c = true
        let old = p
        p.step()
        precondition(p.cpu.stop == reason && p.cpu.pc == old.cpu.pc)
        precondition(p.cpu.r == old.cpu.r && p.cpu.c && !p.cpu.z)
        precondition(p.cpu.ram == old.cpu.ram && p.pixels == old.pixels)
    }

    var alias = PaintProbe(cpu: CPU(model,[
        0x14,1,1,0,0, 0x13,1,1,1,0, 0x23,1,1, 0x22,1,0,
        0x10,1,1, 0x11,1,2,0, 0x21,1,1
    ]))
    alias.cpu.c = true
    alias.cpu.r[1] = 1
    alias.step()
    precondition(alias.cpu.ram[1] == 1 && !alias.cpu.z && alias.cpu.c)
    for zero in [true,true,true,false,true] {
        alias.step()
        precondition(alias.cpu.z == zero && alias.cpu.c)
    }
    alias.step()
    precondition(alias.cpu.z && !alias.cpu.c)

    var branch = PaintProbe(cpu: CPU(model,[0x30,1,0x80]))
    branch.step()
    precondition(branch.cpu.pc == 0x8001)
    branch.step()
    precondition(branch.cpu.stop == "IllegalOpcode")

    var image = [UInt8](repeating: 0, count: 32768)
    image.replaceSubrange(0..<5, with: [0x13,0,1,0xFE,0xFF])
    image.replaceSubrange(32765..., with: [0x10,0,0xA5])
    var end = PaintProbe(cpu: CPU(model,image))
    end.cpu.r[1] = 1
    end.step()
    precondition(end.cpu.r[0] == 0xA5)
    end.cpu.pc = 0xFFFD
    end.step()
    precondition(end.cpu.pc == 0)
    end.step()
    precondition(end.cpu.stop == "Fetch" && end.cpu.pc == 0)
    print("PASS", model.rawValue, "32768 steering, 2048 erase, 4096 draw, fault and CPU edge vectors")
}

// Independent single-attempt vectors for the four v0.1 extensions.
for model in [Model.wrap, .trap] {
    var p = PaintProbe(cpu: CPU(model, [
        0x22,0,1, 0x23,0,1, 0x14,0,1,0xFF,0x40, 0x13,1,1,0xFF,0x40
    ]))
    p.cpu.r = [0x80,1,0,0]
    p.cpu.c = true
    p.step()
    precondition(p.cpu.pc == 0x8003 && p.cpu.r[0] == 0x80 && p.cpu.z && p.cpu.c)
    p.step()
    precondition(p.cpu.pc == 0x8006 && p.cpu.r[0] == 0x81 && !p.cpu.z && p.cpu.c)
    p.step()
    precondition(p.cpu.pc == 0x800B && p.pixels[256] == 0x81 && !p.cpu.z && p.cpu.c)
    p.step()
    precondition(p.cpu.pc == 0x8010 && p.cpu.r[1] == 0x81 && !p.cpu.z && p.cpu.c)
    print("PASS", model.rawValue, "TESTI, OR, STOREX and aliased LOADX hand trace")
}
