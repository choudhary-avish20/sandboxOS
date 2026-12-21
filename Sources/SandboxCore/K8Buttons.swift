/// One snapshot of the eight active-high K8 controller lines.
public struct K8Buttons: OptionSet, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let up = Self(rawValue: 0x01)
    public static let down = Self(rawValue: 0x02)
    public static let left = Self(rawValue: 0x04)
    public static let right = Self(rawValue: 0x08)
    public static let a = Self(rawValue: 0x10)
    public static let b = Self(rawValue: 0x20)
    public static let start = Self(rawValue: 0x40)
    public static let select = Self(rawValue: 0x80)
}
