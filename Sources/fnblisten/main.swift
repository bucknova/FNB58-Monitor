import Foundation
import FNBCore

// Prints readings from an FNB-C2 or FNB58 over USB, and can save the raw reports.
// Usage: fnblisten [--seconds N] [--raw file]
var seconds: Double?
var rawPath: String?
var arguments = Array(CommandLine.arguments.dropFirst())
while !arguments.isEmpty {
    let option = arguments.removeFirst()
    switch option {
    case "--seconds" where !arguments.isEmpty && Double(arguments[0]) != nil: seconds = Double(arguments.removeFirst())
    case "--raw" where !arguments.isEmpty: rawPath = arguments.removeFirst()
    default:
        print("Usage: fnblisten [--seconds N] [--raw file]")
        exit(option == "--help" ? 0 : 2)
    }
}

setlinebuf(stdout)
let epoch = Date()
func now() -> Double { Date().timeIntervalSince(epoch) }
var raw: FileHandle?
if let rawPath {
    guard FileManager.default.createFile(atPath: rawPath, contents: nil), let handle = FileHandle(forWritingAtPath: rawPath) else {
        print("Couldn't create \(rawPath)")
        exit(1)
    }
    raw = handle
}

let session = Session()
session.begin(.usb)
let usb = USBLink()
usb.onAttach = { tester in
    print("Found \(tester.product), serial \(tester.serial ?? "none"), release \(tester.release.map { String(format: "%04X", $0) } ?? "none")")
    guard usb.open == nil else { return }
    if let problem = usb.connect(tester) { print(problem) } else { usb.startStream() }
}
usb.onDetach = { _, wasOpen in
    print("Unplugged")
    if wasOpen { session.linkLost() }
}
usb.onReport = { bytes in
    let t = now()
    session.feedUSB(bytes, at: t)
    if let raw {
        let hex = bytes.map { String(format: "%02X", $0) }.joined()
        try? raw.write(contentsOf: Data((String(format: "%.4f ", t) + hex + "\n").utf8))
    }
}
var ticks = 0
session.onSample = { s in
    ticks += 1
    guard ticks % 10 == 0 else { return }
    print(String(format: "%8.1f s  %8.4f V  %7.4f A  %8.3f W  D+ %.3f  D- %.3f  %.1f C  %.5f Wh", s.t, s.volts, s.amps, s.watts, s.dPlus, s.dMinus, s.celsius, session.energyWh))
}
usb.start()
let keepAlive = Timer(timeInterval: 0.8, repeats: true) { _ in usb.keepAlive() }
RunLoop.main.add(keepAlive, forMode: .common)
print("Waiting for a tester. Connect its HID port to this Mac.")
RunLoop.main.run(until: seconds.map { Date().addingTimeInterval($0) } ?? .distantFuture)
let info = session.usbInfo
usb.close()
try? raw?.close()
if let info { print("Model \(info.modelName ?? "\(info.model)"), firmware \(info.firmwareVersion)") }
print("\(session.frameCount) reports, \(session.badChecksums) bad checksums, \(session.unknownCount) of other types")
exit(session.samples.isEmpty ? 1 : 0)
