/// An immutable, packed snapshot of the MB-1 display memory.
public struct D64Frame: Equatable, Sendable {
    public static let width = 64
    public static let height = 64
    public static let bytesPerRow = width / 8
    public static let byteCount = bytesPerRow * height
    static let addresses = 0x4000..<(0x4000 + byteCount)

    public let bytes: [UInt8]

    fileprivate init(bus: MemoryBus) {
        bytes = bus.framebuffer
    }

    /// Top-left origin. A coordinate outside the display has no pixel.
    public func pixel(x: Int, y: Int) -> Bool? {
        guard (0..<Self.width).contains(x), (0..<Self.height).contains(y) else { return nil }
        let byte = bytes[y * Self.bytesPerRow + x / 8]
        return byte & (0x80 >> (x % 8)) != 0
    }
}

extension MemoryBus {
    /// Later CPU writes leave previously captured frames unchanged.
    public var frame: D64Frame { D64Frame(bus: self) }
}
