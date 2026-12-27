import Foundation
import IOKit.hid

enum Gesture: String, Codable, CaseIterable {
    case left, right, press, hold, heldLeft, heldRight
}

struct HoldSettings: Codable, Equatable {
    var duration = 0.55
    var onRelease = false
}

struct DialDecoder {
    private var pressedAt: TimeInterval?
    var isDown: Bool { pressedAt != nil }
    private var turned = false
    private(set) var consumed = false
    var threshold = 0.55
    var pending: Bool { isDown && !turned && !consumed }
    mutating func consume() { if isDown { consumed = true } }

    mutating func decode(_ bytes: UnsafeBufferPointer<UInt8>, reportID: UInt32,
                         now: TimeInterval) -> [Gesture] {
        guard reportID == 1, bytes.count >= 2 else { return [] }
        // Numbered HID reports normally include the ID. Accept a stripped
        // two-byte payload as well, using the ID supplied by IOKit.
        let offset = bytes.count == 2 ? 0 : 1
        guard offset == 0 || bytes[0] == 1 else { return [] }
        let down = bytes[offset] & 1 != 0
        let delta = Int(Int8(bitPattern: bytes[offset + 1]))
        if down && pressedAt == nil {
            consumed = false
            pressedAt = now
            turned = false
        }
        let start = pressedAt
        if !down { pressedAt = nil }
        if delta != 0 {
            let gesture: Gesture
            if start != nil {
                turned = true
                gesture = delta > 0 ? .heldRight : .heldLeft
            } else {
                gesture = delta > 0 ? .right : .left
            }
            return Array(repeating: gesture, count: abs(delta))
        }
        guard !down, let start, !turned, !consumed else { return [] }
        return [now - start >= threshold ? .hold : .press]
    }
}

final class DialInput {
    let haptics = Haptics()
    var onStatus: (String) -> Void = { _ in }
    var onButton: (Bool) -> Void = { _ in }
    var onEvent: (Gesture) -> Void = { _ in }

    var holdSettings: () -> HoldSettings = { HoldSettings(onRelease:true) }
    var allowHeldRotation: () -> Bool = { false }
    private var timer: Timer?

    func cancelHold() {
        timer?.invalidate()
        timer = nil
        decoder.consume()
    }

    func process(_ bytes: UnsafeBufferPointer<UInt8>, reportID: UInt32) {
        let wasDown = decoder.isDown
        let events = decoder.decode(bytes,reportID:reportID,now:ProcessInfo.processInfo.systemUptime)
        if !wasDown && decoder.isDown {
            let config = holdSettings()
            decoder.threshold = config.duration
            if !config.onRelease && decoder.pending {
                let task = Timer(timeInterval:config.duration,repeats:false) { [weak self] _ in
                    guard let self, self.decoder.pending else { return }
                    self.decoder.consume()
                    self.timer = nil
                    self.onEvent(.hold)
                }
                timer = task
                RunLoop.main.add(task,forMode:.common)
            }
        }
        if !decoder.pending {
            timer?.invalidate()
            timer = nil
        }
        if wasDown != decoder.isDown { onButton(decoder.isDown) }
        for event in events {
            if decoder.consumed && (event == .heldRight || event == .heldLeft) && !allowHeldRotation() { continue }
            onEvent(event)
        }
    }

    private var manager: IOHIDManager?
    private var decoder = DialDecoder()
    private static let options = IOOptionBits(kIOHIDOptionsTypeSeizeDevice)

    func start() {
        precondition(Thread.isMainThread)
        guard manager == nil else { return }
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        self.manager = manager
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerSetDeviceMatching(manager, [
            kIOHIDVendorIDKey: 0x045E, kIOHIDProductIDKey: 0x091B
        ] as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, result, _, device in
            guard let context else { return }
            let reader = Unmanaged<DialInput>.fromOpaque(context).takeUnretainedValue()
            reader.status(result)
            if result == kIOReturnSuccess { reader.haptics.connect(device) }
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, _ in
            guard let context else { return }
            let reader = Unmanaged<DialInput>.fromOpaque(context).takeUnretainedValue()
            reader.haptics.connect(nil)
            reader.cancelHold()
            reader.onButton(false)
            reader.decoder = DialDecoder()
            reader.onStatus("Waiting for Dial")
        }, context)
        IOHIDManagerRegisterInputReportCallback(manager, { context, result, _, type, id, bytes, count in
            guard let context, result == kIOReturnSuccess, type == kIOHIDReportTypeInput,
                  count >= 2 else { return }
            let reader = Unmanaged<DialInput>.fromOpaque(context).takeUnretainedValue()
            reader.process(UnsafeBufferPointer(start:bytes,count:count),reportID:id)
        }, context)
        onStatus("Waiting for Dial")
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        let result = IOHIDManagerOpen(manager, Self.options)
        if result != kIOReturnSuccess { status(result) }
    }

    private func status(_ result: IOReturn) {
        switch result {
        case kIOReturnSuccess: onStatus("Connected")
        case kIOReturnNotPermitted, kIOReturnNotPrivileged: onStatus("Input access denied")
        default: onStatus("Dial unavailable")
        }
    }

    func stop() {
        cancelHold()
        if decoder.isDown { onButton(false) }
        decoder = DialDecoder()
        haptics.connect(nil)
        if let manager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(manager, Self.options)
            self.manager = nil
        }
    }
    deinit { stop() }
}
