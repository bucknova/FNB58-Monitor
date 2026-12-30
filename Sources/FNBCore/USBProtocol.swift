import Foundation

/// USB HID protocol shared by the FNB58 and FNB-C2.
///
/// Every report is 64 bytes: `AA <type> <61 bytes of data> <check>`, where `check` is a CRC-8
/// (poly 0x39, init 0x42) over bytes 1 to 62. This differs from the Bluetooth framing.
public enum USBProtocol {
    public static let vendorID = 0x2E3C
    public static let productID = 0x5558
    public static let reportLength = 64
    public static let measurementType: UInt8 = 0x04
    public static let infoType: UInt8 = 0x03
    public static let samplesPerReport = 4
    private static let sampleLength = 15

    public static let start = command(0x81)
    public static let stream = command(0x82)
    /// Must be repeated about once a second or the tester stops sending.
    public static let keepAlive = command(0x83)

    public struct Reading: Equatable, Sendable {
        public let volts: Double
        public let amps: Double
        public let dPlus: Double
        public let dMinus: Double
        public let celsius: Double
    }

    public struct Info: Equatable, Sendable {
        public let model: UInt16
        public let firmwareRaw: UInt16
        public var firmwareVersion: String { String(format: "%.2f", Double(firmwareRaw) / 100) }
        /// Nil when the model isn't one seen or documented.
        public var modelName: String? {
            switch model {
            case 0xC2: "FNB-C2"
            case 58: "FNB58"
            default: nil
            }
        }
    }

    public enum Report: Equatable, Sendable {
        case measurements([Reading])
        case info(Info)
        case other(type: UInt8)
        case badChecksum
        case malformed
    }

    public static func check<S: Sequence>(_ bytes: S) -> UInt8 where S.Element == UInt8 {
        var crc: UInt8 = 0x42
        for byte in bytes {
            crc ^= byte
            for _ in 0..<8 { crc = (crc & 0x80) != 0 ? (crc << 1) ^ 0x39 : crc << 1 }
        }
        return crc
    }

    public static func command(_ opcode: UInt8) -> [UInt8] {
        var report = [UInt8](repeating: 0, count: reportLength)
        report[0] = 0xAA
        report[1] = opcode
        report[reportLength - 1] = check(report[1..<(reportLength - 1)])
        return report
    }

    public static func decode(_ r: [UInt8]) -> Report {
        guard r.count == reportLength, r[0] == 0xAA else { return .malformed }
        guard check(r[1..<(reportLength - 1)]) == r[reportLength - 1] else { return .badChecksum }
        func u16(_ i: Int) -> UInt16 { UInt16(r[i]) | UInt16(r[i + 1]) << 8 }
        if r[1] == infoType { return .info(Info(model: u16(6), firmwareRaw: u16(8))) }
        guard r[1] == measurementType else { return .other(type: r[1]) }
        func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i + 2)) << 16 }
        return .measurements((0..<samplesPerReport).map { n in
            let o = 2 + n * sampleLength
            return Reading(volts: Double(u32(o)) / 100_000, amps: Double(u32(o + 4)) / 100_000,
                           dPlus: Double(u16(o + 8)) / 1000, dMinus: Double(u16(o + 10)) / 1000,
                           celsius: Double(u16(o + 13)) / 10)
        })
    }
}
