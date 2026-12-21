
// Reference controller for the cartridge probes. Time is supplied by the caller.
enum TrialClock: Int, CaseIterable { case c1 = 500, c2 = 1000, c4 = 2000 }
enum Playback: Int, CaseIterable { case half = 1, normal = 2, double = 4 }
enum Slot { case a, b }

struct ScheduleProbe {
    private(set) var board: BoardFixture
    private(set) var clock: TrialClock
    private(set) var display = true
    private(set) var machine: PaintProbe?
    private(set) var phase = 0
    private(set) var attempts = 0
    private(set) var removed: [Range<Int>] = []
    let model: Model
    let image: [UInt8]
    var paused = false
    var speed = Playback.normal
    var keys: UInt8 = 0

    init(_ model: Model, _ image: [UInt8], _ clock: TrialClock = .c2,
         board: BoardFixture = BoardFixture(a: .m1, b: .m4)) {
        self.model = model
        self.image = image
        self.clock = clock
        self.board = board
    }

    var running: Bool { machine != nil && machine?.cpu.stop == nil }
    var output: [UInt8]? { display ? machine?.pixels : nil }

    mutating func powerOn() {
        guard machine == nil, display else { return }
        machine = board.boot(image, model: model)
    }

    mutating func powerOff() {
        machine = nil
        phase = 0
        attempts = 0
        removed.removeAll()
    }

    mutating func restart() {
        powerOff()
        powerOn()
    }

    mutating func setClock(_ value: TrialClock) {
        guard machine == nil else { return }
        clock = value
    }

    mutating func setDisplay(_ connected: Bool) { display = connected }

    mutating func setRAM(_ slot: Slot, _ module: Module) {
        let old = slot == .a ? board.a : board.b
        guard old != module else { return }
        if machine != nil {
            guard module == .empty else { return }
            // The surviving slot retains its original range even after A is lost.
            let count = machine!.cpu.ram.count
            let range = slot == .a ? 0..<old.rawValue : (count-old.rawValue)..<count
            removed.append(range)
            machine!.cpu.stop = "RamRemoved"
        }
        board = BoardFixture(a: slot == .a ? module : board.a,
                             b: slot == .b ? module : board.b)
    }

    func inspectRAM(_ address: Int) -> UInt8? {
        guard let ram = machine?.cpu.ram, ram.indices.contains(address),
              !removed.contains(where: { $0.contains(address) }) else { return nil }
        return ram[address]
    }

    private mutating func attempt() {
        machine!.buttons = keys
        machine!.step()
        attempts += 1
    }

    mutating func step() {
        guard paused && running else { return }
        attempt()
    }

    // Consume at most 64 ms per call. The caller retains any unconsumed interval.
    mutating func advance(_ nanos: Int) -> Int {
        precondition(nanos >= 0)
        let elapsed = min(nanos, 64_000_000)
        guard running && !paused else { return nanos - elapsed }
        let unit = 2_000_000_000
        let total = phase + elapsed * clock.rawValue * speed.rawValue
        phase = total % unit
        for _ in 0..<(total / unit) {
            attempt()
            if !running { phase = 0; break }
        }
        return nanos - elapsed
    }
}
