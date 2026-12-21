
extension ScheduleProbe {
    // Offline replay drains all bounded batches before applying the next event.
    mutating func replay(_ nanos: Int, chunk: Int = 64_000_000) {
        var remaining = nanos
        while remaining > 0 {
            let size = min(chunk,remaining)
            remaining -= size - advance(size)
        }
    }
}

let loopIO: [UInt8] = [0x11,0,0,0x42, 0x12,0,0,0x40, 0x30,0,0x80]
for model in [Model.wrap, .trap] {
    for clock in TrialClock.allCases {
        for speed in Playback.allCases {
            var p = ScheduleProbe(model,loopIO,clock)
            p.speed = speed
            p.powerOn()
            var q = p
            for (time,keys) in [(17_123_457,0x81),(50_000_001,0),(932_876_542,8)] {
                p.keys = UInt8(keys)
                q.keys = p.keys
                p.replay(time)
                q.replay(time, chunk: 1_111_113)
                let a = p.machine!, b = q.machine!
                precondition(p.phase == q.phase && p.attempts == q.attempts)
                precondition(a.cpu.pc == b.cpu.pc && a.cpu.r == b.cpu.r && a.cpu.ram == b.cpu.ram)
                precondition(a.cpu.z == b.cpu.z && a.cpu.c == b.cpu.c && a.cpu.stop == b.cpu.stop)
                precondition(a.pixels == b.pixels && a.buttons == b.buttons)
            }
            precondition(p.phase == 0 && p.attempts == clock.rawValue * speed.rawValue / 2)
        }
    }
    var p = ScheduleProbe(model,loopIO)
    p.step()
    p.setDisplay(false)
    p.powerOn()
    precondition(p.machine == nil)
    p.setDisplay(true)
    p.powerOn()
    p.step()
    p.replay(500_000)
    precondition(p.attempts == 0)
    p.paused = true
    p.keys = 0x81
    p.replay(1_000_000_000)
    precondition(p.attempts == 0 && p.machine!.buttons == 0)
    p.step()
    p.keys = 0
    p.setDisplay(false)
    p.step()
    precondition(p.paused && p.attempts == 2 && p.output == nil && p.machine!.pixels[0] == 0x81)
    p.setDisplay(true)
    precondition(p.output![0] == 0x81)
    p.paused = false
    p.speed = .double
    p.replay(249_999)
    precondition(p.attempts == 2)
    p.replay(1)
    precondition(p.attempts == 3)
    p.setDisplay(false)
    p.replay(1_000_000)
    p.setDisplay(true)
    precondition(p.attempts == 5 && p.output![0] == 0)
    p.paused = true
    p.restart()
    precondition(p.paused && p.speed == .double && p.attempts == 0 && p.phase == 0)
    precondition(p.machine!.cpu.pc == 0x8000 && p.machine!.buttons == 0)
    p.setDisplay(false)
    p.restart()
    precondition(p.machine == nil)

    for (bytes,stop) in [([UInt8(0xFF)],"HALT"),([0xFE],"IllegalOpcode"),
                         ([0x11,0,0,0x43],"DataAccess 4300")] {
        var t = ScheduleProbe(model,bytes)
        t.powerOn()
        t.replay(50_000_000)
        t.paused = true
        t.step()
        t.paused = false
        t.replay(10_000_000)
        precondition(t.attempts == 1 && t.machine!.cpu.stop == stop && t.machine!.cpu.pc == 0x8000)
        t.restart()
        precondition(t.running && t.attempts == 0)
        t.paused = true
        t.step()
        precondition(t.attempts == 1 && t.machine!.cpu.stop == stop)
    }

    for slot in [Slot.a,.b] {
        for paused in [true,false] {
            // Write different markers to A and B before pulling either module.
            var m = ScheduleProbe(model,[0x10,0,1, 0x12,0,0,0, 0x10,0,2, 0x12,0,0,4, 0xFF])
            m.powerOn()
            m.replay(4_500_000)
            m.paused = paused
            m.setClock(.c4)
            m.setRAM(slot,.m8)
            precondition(m.clock == .c2 && m.board.a == .m1 && m.board.b == .m4)
            m.setRAM(slot,.empty)
            precondition(m.machine!.cpu.stop == "RamRemoved" && m.machine!.cpu.pc == 0x800E)
            precondition(m.inspectRAM(0) == (slot == .a ? nil : 1))
            precondition(m.inspectRAM(1024) == (slot == .b ? nil : 2))
            m.setRAM(slot,.m8)
            m.step()
            m.paused = false
            m.replay(1_000_000)
            precondition(m.attempts == 4 && !m.running)
            m.powerOff()
            m.setClock(.c4)
            m.powerOn()
            precondition(m.running && m.clock == .c4 && m.inspectRAM(0) == 0)
            precondition(m.machine!.cpu.ram.count == (slot == .a ? 4096 : 1024))
        }
    }
    var single = ScheduleProbe(model,loopIO,board: BoardFixture(a:.empty,b:.m1))
    single.powerOn()
    single.setRAM(.b,.empty)
    single.restart()
    precondition(single.machine == nil)
    single.setRAM(.a,.m4)
    single.powerOn()
    precondition(single.running)
    print("PASS",model.rawValue,"replay, controls, stops, live changes and recovery")
}

// 64 slots per poll. Echo K8 to pixel byte zero, refresh 30 more bytes
// from RAM, save the sample, then repeat. No host-side drawing.
var pollImage: [UInt8] = [0x11,0,0,0x42, 0x12,0,0,0x40]
for i in UInt8(1)...30 {
    pollImage += [0x11,1,i,0, 0x12,1,i,0x40]
}
pollImage += [0x12,0,0,0, 0x30,0,0x80]
for clock in TrialClock.allCases {
    let period = 1_000_000_000 / clock.rawValue
    var latency = [Int]()
    for offset in 0..<64 {
        var p = ScheduleProbe(.wrap,pollImage,clock,board: BoardFixture(a:.m4,b:.empty))
        p.powerOn()
        p.replay(offset * period)
        p.keys = 1
        for delay in 1...65 {
            p.replay(period)
            if p.output![0] == 1 {
                latency.append(delay * period)
                break
            }
        }
    }
    precondition(latency.sorted() == (2...65).map { $0 * period })
    let mean = Double(latency.reduce(0,+)) / 64_000_000
    print("PASS",clock,"64 poll phases, latency ms",Double(latency.min()!)/1e6,mean,Double(latency.max()!)/1e6)
}
var capped = ScheduleProbe(.wrap,loopIO,.c4)
capped.powerOn()
capped.speed = .double
let remainder = capped.advance(100_000_000)
precondition(capped.attempts == 256 && remainder == 36_000_000)
capped.replay(remainder)
precondition(capped.attempts == 400)
