
// Run through run.sh. Garden uses the original CPU without extensions.
let garden: [UInt8] = [
    0x10,0,0xFE, 0x10,1,1, // counter, increment
    0x20,0,1, 0x12,0,0,0, // ADD, publish growth to RAM
    0x31,0x13,0x80, 0x30,6,0x80, 0xFF
]
for model in [Model.wrap, .trap] {
    var cpu = CPU(model, garden)
    let common: [UInt16] = [0x8003,0x8006,0x8009,0x800D,0x8010,0x8006]
    let wraps = model == .wrap
    let tail: [UInt16] = wraps ? [0x8009,0x800D,0x8013,0x8013] : [0x8006]
    show("Garden " + model.rawValue, run(&cpu, common + tail, wraps ? "HALT" : "Arithmetic"))
    precondition(cpu.r == [wraps ? 0 : 255,1,0,0] && cpu.ram[0] == cpu.r[0])
    precondition(cpu.z == wraps && cpu.c == wraps)
}

// Spec harness only. Delegate unchanged arithmetic and control flow to Phase 0.
struct PaintProbe {
    var cpu: CPU
    var pixels = [UInt8](repeating: 0, count: 512)
    var buttons: UInt8 = 0

    mutating func step() {
        precondition(cpu.stop == nil)
        let offset = Int(cpu.pc) - 0x8000
        guard cpu.rom.indices.contains(offset),
              [0x11,0x12,0x13,0x14,0x22,0x23].contains(cpu.rom[offset]) else {
            _ = cpu.step()
            return
        }
        let op = cpu.rom[offset]
        let indexed = op == 0x13 || op == 0x14
        let length = op >= 0x22 ? 3 : indexed ? 5 : 4
        guard offset + length <= cpu.rom.count else {
            _ = cpu.fault("Truncated")
            return
        }
        let d = Int(cpu.rom[offset+1]), s = Int(cpu.rom[offset+2])
        guard d < 4, !(indexed || op == 0x23) || s < 4 else {
            _ = cpu.fault("BadRegister")
            return
        }
        switch op {
        case 0x22:
            cpu.z = (cpu.r[d] & UInt8(s)) == 0
        case 0x23:
            cpu.r[d] |= cpu.r[s]
            cpu.z = cpu.r[d] == 0
        default:
            let end = offset + length
            let base = Int(cpu.rom[end-2]) + 256 * Int(cpu.rom[end-1])
            let address = base + (indexed ? Int(cpu.r[s]) : 0)
            let pixel = address - 0x4000
            let ram = cpu.ram.indices.contains(address)
            let fault = "DataAccess " + hex(address, 4)
            if op == 0x11 || op == 0x13 {
                if ram { cpu.r[d] = cpu.ram[address] }
                else if pixels.indices.contains(pixel) { cpu.r[d] = pixels[pixel] }
                else if address == 0x4200 { cpu.r[d] = buttons }
                else if cpu.inROM(address) { cpu.r[d] = cpu.rom[address-0x8000] }
                else { _ = cpu.fault(fault); return }
                cpu.z = cpu.r[d] == 0
            } else if ram { cpu.ram[address] = cpu.r[d] }
            else if pixels.indices.contains(pixel) { pixels[pixel] = cpu.r[d] }
            else { _ = cpu.fault(fault); return }
        }
        cpu.pc &+= UInt16(length)
    }
}

let painter: [UInt8] = [
    0x10,1,0xFE, 0x10,2,1, // index and mask for (55,63)
    0x13,0,1,1,3, 0x23,0,2, 0x14,0,1,1,3, 0x14,0,1,0,0x41,
    0x20,1,2, 0x10,2,0x80, // advance to (56,63)
    0x13,0,1,1,3, 0x23,0,2, 0x14,0,1,1,3, 0x14,0,1,0,0x41,
    0xFF
]
for model in [Model.wrap, .trap] {
    for capacity in [1024, 4096] {
        print("Painter", model.rawValue, capacity)
        var probe = PaintProbe(cpu: CPU(model, painter))
        probe.cpu.ram = Array(repeating: 0, count: capacity)
        probe.cpu.ram[0x03FF] = 0x80 // existing stroke
        for _ in 0..<13 where probe.cpu.stop == nil {
            let pc = probe.cpu.pc
            probe.step()
            print(hex(pc,4), probe.cpu.r.map { hex($0) }, probe.cpu.stop ?? "running")
        }
        precondition(probe.cpu.ram[0x03FF] == 0x81 && probe.pixels[510] == 0x81)
        precondition(!probe.cpu.z && !probe.cpu.c)
        if capacity == 1024 {
            precondition(probe.cpu.stop == "DataAccess 0400" && probe.cpu.pc == 0x801E)
            precondition(probe.cpu.r == [0x81,0xFF,0x80,0] && probe.pixels[511] == 0)
        } else {
            precondition(probe.cpu.stop == "HALT" && probe.cpu.pc == 0x8030)
            precondition(probe.cpu.ram[0x0400] == 0x80 && probe.pixels[511] == 0x80)
        }
    }
}
print("PASS Garden on both CPUs and Painter on both CPUs at both RAM sizes")
