import Foundation
import IOKit.hid

/// A tester's USB HID interface. The FNB58 and FNB-C2 identify themselves identically.
public struct USBTester: Identifiable, Equatable {
    public let id: UInt64
    public let product: String
    public let serial: String?
    /// The device release number, which may help tell models apart.
    public let release: Int?
    let device: IOHIDDevice

    public static func == (a: USBTester, b: USBTester) -> Bool { a.id == b.id }
}

/// Finds testers over USB and exchanges 64-byte reports with one of them.
/// Create it and use it on the main thread. Callbacks arrive there too.
public final class USBLink {
    public private(set) var testers: [USBTester] = []
    public private(set) var open: USBTester?
    public var onAttach: ((USBTester) -> Void)?
    /// The flag says whether the unplugged tester was the open one.
    public var onDetach: ((USBTester, Bool) -> Void)?
    public var onReport: (([UInt8]) -> Void)?

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let buffer: UnsafeMutablePointer<UInt8>
    private let bufferSize = 256
    // Writes can block while a tester is unresponsive, so they stay off the main thread.
    private let writes = DispatchQueue(label: "local.fnb58monitor.usb-writes")

    public init() {
        buffer = .allocate(capacity: bufferSize)
        buffer.initialize(repeating: 0, count: bufferSize)
    }

    deinit {
        close()
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        buffer.deallocate()
    }

    /// Starts watching. Testers already plugged in are reported through `onAttach` as well.
    public func start() {
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: USBProtocol.vendorID, kIOHIDProductIDKey: USBProtocol.productID,
        ] as CFDictionary)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            Unmanaged<USBLink>.fromOpaque(context!).takeUnretainedValue().attached(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            Unmanaged<USBLink>.fromOpaque(context!).takeUnretainedValue().detached(device)
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    }

    /// Returns nil on success, or a message explaining the failure.
    public func connect(_ tester: USBTester) -> String? {
        close()
        let result = IOHIDDeviceOpen(tester.device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard result == kIOReturnSuccess else {
            return String(format: "macOS couldn't open the tester's USB connection (error %08X).", UInt32(bitPattern: result))
        }
        open = tester
        IOHIDDeviceRegisterInputReportCallback(tester.device, buffer, bufferSize, { context, _, _, _, _, bytes, length in
            guard let context else { return }
            var report = Array(UnsafeBufferPointer(start: bytes, count: length))
            // Some stacks put the report ID, zero here, in front.
            if report.count == USBProtocol.reportLength + 1, report[0] == 0 { report.removeFirst() }
            Unmanaged<USBLink>.fromOpaque(context).takeUnretainedValue().onReport?(report)
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(tester.device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        return nil
    }

    public func close() {
        guard let tester = open else { return }
        open = nil
        IOHIDDeviceRegisterInputReportCallback(tester.device, buffer, bufferSize, nil, nil)
        IOHIDDeviceClose(tester.device, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    /// Sends the sequence that starts the data stream.
    public func startStream() {
        send(USBProtocol.start)
        writes.async { Thread.sleep(forTimeInterval: 0.05) }
        send(USBProtocol.stream)
        writes.async { Thread.sleep(forTimeInterval: 0.05) }
        send(USBProtocol.stream)
    }

    public func keepAlive() { send(USBProtocol.keepAlive) }

    private func send(_ report: [UInt8]) {
        guard let device = open?.device else { return }
        writes.async {
            _ = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, report, report.count)
        }
    }

    private func attached(_ device: IOHIDDevice) {
        func number(_ key: String) -> Int? { IOHIDDeviceGetProperty(device, key as CFString) as? Int }
        func text(_ key: String) -> String? { IOHIDDeviceGetProperty(device, key as CFString) as? String }
        // Skip any other HID interface the tester may offer.
        guard (number(kIOHIDMaxInputReportSizeKey) ?? 0) >= USBProtocol.reportLength,
              (number(kIOHIDMaxOutputReportSizeKey) ?? 0) >= USBProtocol.reportLength else { return }
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &id)
        guard !testers.contains(where: { $0.id == id }) else { return }
        let tester = USBTester(id: id, product: text(kIOHIDProductKey) ?? "USB tester",
                               serial: text(kIOHIDSerialNumberKey), release: number(kIOHIDVersionNumberKey), device: device)
        testers.append(tester)
        onAttach?(tester)
    }

    private func detached(_ device: IOHIDDevice) {
        guard let index = testers.firstIndex(where: { CFEqual($0.device, device) }) else { return }
        let tester = testers.remove(at: index)
        let wasOpen = open == tester
        if wasOpen { close() }
        onDetach?(tester, wasOpen)
    }
}
