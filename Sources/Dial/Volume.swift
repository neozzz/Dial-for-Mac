import AudioToolbox
import CoreAudio
import Foundation

enum VolumeCurve: String, CaseIterable {
    case logarithmic = "Logarithmic", linear = "Linear"
    static var current: Self {
        Self(rawValue: UserDefaults.standard.string(forKey:"volumeCurve") ?? "") ?? .logarithmic
    }
    // Position on the dial is proportional to log(1 + 9 * volume).
    func level(_ position: Double) -> Double {
        self == .linear ? position : (pow(10,position)-1)/9
    }
    func position(_ volume:Double) -> Double {
        self == .linear ? volume : log10(1 + 9 * max(0,volume))
    }
    func step(_ volume: Double, _ direction: Double) -> Double {
        let position = position(volume)
        return level(min(1,max(0,position + direction/48)))
    }
}

enum VolumeStep: String, CaseIterable {
    case curve = "Curve", half = "½ segment", full = "1 segment"
    static var current: Self {
        if let key = UserDefaults.standard.string(forKey:"volumeStep"), let step = Self(rawValue:key) {
            return step
        }
        return UserDefaults.standard.object(forKey:"precisionVolume") as? Bool == false ? .full : .half
    }
    var ticks: Double { self == .half ? 32 : 16 }
    func quantize(_ level:Double) -> Double {
        self == .curve ? level : (level*ticks).rounded()/ticks
    }
}

// Keep the unrounded position across detents. Reset on external volume changes.
struct VolumeMotion {
    private var position = 0.0
    private var output = -1.0
    private var device: AudioDeviceID?
    private var mode: VolumeStep?
    private var curve: VolumeCurve?
    mutating func advance(_ level:Double, steps:Double, device:AudioDeviceID,
                          mode:VolumeStep, curve:VolumeCurve) -> Double {
        if self.device != device || self.mode != mode || self.curve != curve || abs(output-level) > 0.0001 {
            position = curve.position(level)*48
        }
        self.device = device
        self.mode = mode
        self.curve = curve
        position = min(48,max(0,position + steps))
        output = mode.quantize(curve.level(position/48))
        // If a keyboard or another app left the volume between marks,
        // never move in the opposite direction on the first click.
        if (output-level)*steps < 0 && abs(output-level) > 0.0001 {
            output = steps > 0 ? ceil(level*mode.ticks)/mode.ticks : floor(level*mode.ticks)/mode.ticks
            position = curve.position(output)*48
        }
        return output
    }
}

enum OutputVolume {
    private static var motion = VolumeMotion()
    static var onWrite: ((Double) -> Void)?
    static func access(_ direction: Double = 0, changed: (Float32,Float32) -> Void = { _,_ in }) -> Float32? {
        var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject),&address,0,nil,&size,&device) == noErr else { return nil }
        address.mScope = kAudioDevicePropertyScopeOutput
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume,kAudioDevicePropertyVolumeScalar] {
            address.mSelector = selector
            var writable: DarwinBoolean = false
            var value: Float32 = 0
            size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectIsPropertySettable(device,&address,&writable) == noErr, writable.boolValue,
                  AudioObjectGetPropertyData(device,&address,0,nil,&size,&value) == noErr,
                  value.isFinite, (0...1).contains(value) else { continue }
            if direction == 0 { return value }
            let old = value
            var next = motion
            value = Float32(next.advance(Double(old),steps:direction,device:device,mode:VolumeStep.current,curve:VolumeCurve.current))
            if old == value || AudioObjectSetPropertyData(device,&address,0,nil,size,&value) == noErr {
                motion = next
                onWrite?(Double(value))
                changed(old,value)
                return value
            }
        }
        return nil
    }
}

struct RotationSettings: Codable, Equatable {
    var sensitivity = 1.0
    var acceleration = 0.0

    var bounded: Self {
        Self(sensitivity:min(2,max(0.25,sensitivity)), acceleration:min(1,max(0,acceleration)))
    }
}

struct RotationTracker {
    private var lastTime: TimeInterval?
    private var lastDirection = 0
    mutating func steps(_ direction: Int, at now: TimeInterval, settings: RotationSettings) -> Double {
        let interval = now - (lastTime ?? now - 1)
        let speed = direction == lastDirection ? min(1, max(0, (0.18 - interval) / 0.14)) : 0
        lastTime = now
        lastDirection = direction
        return Double(direction) * settings.sensitivity * (1 + settings.acceleration * speed)
    }
}

func curvePoint(_ curve: VolumeCurve, position: Double, size: CGSize) -> CGPoint {
    let area = CGRect(origin:.zero,size:size).insetBy(dx:7,dy:7)
    return CGPoint(x:area.minX + position * area.width, y:area.maxY - curve.level(position) * area.height)
}

import Cocoa

// Optional private macOS OSD bridge. Never use a key event to trigger the HUD:
// doing so would apply a second volume change after the Core Audio write.
enum SystemVolumeIndicator {
    private typealias Display = @convention(c) (AnyObject,Selector,Int64,UInt32,UInt32,UInt32,UInt32,UInt32,Bool) -> Void
    private static let selector = NSSelectorFromString("showImage:onDisplayID:priority:msecUntilFade:filledChiclets:totalChiclets:locked:")
    private static let bridge: (AnyObject,Display)? = {
        let shared = NSSelectorFromString("sharedManager")
        guard Bundle(path:"/System/Library/PrivateFrameworks/OSD.framework")?.load() == true,
              let cls = NSClassFromString("OSDManager") as? NSObject.Type,
              let factory = class_getClassMethod(cls,shared),
              let factoryType = method_getTypeEncoding(factory), String(cString:factoryType) == "@16@0:8",
              let method = class_getInstanceMethod(cls,selector),
              let signature = method_getTypeEncoding(method),
              String(cString:signature) == "v48@0:8q16I24I28I32I36I40B44",
              let manager = cls.perform(shared)?.takeUnretainedValue() else { return nil }
        return (manager,unsafeBitCast(method_getImplementation(method),to:Display.self))
    }()
    static var available: Bool { bridge != nil }
    static func show(_ level: Float32) {
        guard let (manager,display) = bridge else { return }
        let filled = UInt32((min(1,max(0,level))*1024).rounded())
        display(manager,selector,level == 0 ? 4 : 3,CGMainDisplayID(),500,1500,filled,1024,false)
    }
}

// Listen on the main queue so system changes and Dial writes update the same UI.
final class VolumeObserver {
    private var removals: [() -> Void] = []
    private var output: AudioDeviceID?
    var onLevel: (Double?) -> Void = { _ in }

    private func listen(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope) {
        var address = AudioObjectPropertyAddress(mSelector:selector,mScope:scope,mElement:kAudioObjectPropertyElementMain)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _,_ in self?.refresh() }
        guard AudioObjectHasProperty(object,&address),
              AudioObjectAddPropertyListenerBlock(object,&address,.main,block) == noErr else { return }
        removals.append { AudioObjectRemovePropertyListenerBlock(object,&address,.main,block) }
    }
    func refresh() {
        var address = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        _ = AudioObjectGetPropertyData(system,&address,0,nil,&size,&device)
        if output != device {
            removals.forEach { $0() }
            removals.removeAll()
            output = device
            listen(system,kAudioHardwarePropertyDefaultOutputDevice,kAudioObjectPropertyScopeGlobal)
            if device != 0 {
                for key in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume,kAudioDevicePropertyVolumeScalar,kAudioDevicePropertyVolumeDecibels] {
                    listen(device,key,kAudioDevicePropertyScopeOutput)
                }
            }
        }
        onLevel(OutputVolume.access().map(Double.init))
    }
    deinit { removals.forEach { $0() } }
}
