import Foundation
import CoreAudio
import AudioToolbox
import AppKit

func getProp<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ val: inout T) -> OSStatus {
    var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    return AudioObjectGetPropertyData(obj, &addr, 0, nil, &size, &val)
}

func setProp<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ val: inout T) -> OSStatus {
    var addr = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    let size = UInt32(MemoryLayout<T>.size)
    return AudioObjectSetPropertyData(obj, &addr, 0, nil, size, &val)
}

func getUID(_ dev: AudioDeviceID) -> String {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var cf: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let st = AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &cf)
    guard st == 0, let s = cf?.takeRetainedValue() else { return "" }
    return s as String
}

func dotColor() -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    p.arguments = ["-x", "/tmp/probe_dot.png"]
    try? p.run(); p.waitUntilExit()
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: "/tmp/probe_dot.png")),
          let rep = NSBitmapImageRep(data: data) else { return "ERR" }
    var sumR = 0, sumG = 0, sumB = 0, n = 0
    for y in 8..<min(22, rep.pixelsHigh) {
        for x in 848..<min(862, rep.pixelsWide) {
            guard let c = rep.colorAt(x: x, y: y) else { continue }
            let r = Int(c.redComponent * 255 + 0.5)
            let g = Int(c.greenComponent * 255 + 0.5)
            let b = Int(c.blueComponent * 255 + 0.5)
            if max(r, g, b) - min(r, g, b) > 90 { sumR += r; sumG += g; sumB += b; n += 1 }
        }
    }
    if n == 0 { return "NONE" }
    let r = sumR / n, g = sumG / n, b = sumB / n
    let kind = (r > 180 && g > 100) ? "ORANGE" : (b > 150 ? "PURPLE" : "OTHER")
    return "\(kind)(\(n):\(r),\(g),\(b))"
}

func analyze(_ samples: [Float]) -> String {
    if samples.isEmpty { return "empty" }
    let trim = min(9600, samples.count / 4)
    let slice = samples[trim..<(samples.count - trim)]
    var peak: Float = 0
    var gaps = 0, missing = 0, run = 0
    for v in slice {
        let a = abs(v)
        if a > peak { peak = a }
        if a < 700.0 / 32768.0 { run += 1 } else {
            if run >= 8 { gaps += 1; missing += run }
            run = 0
        }
    }
    if run >= 8 { gaps += 1; missing += run }
    return String(format: "n=%d peak=%.0f gaps=%d miss=%dms", samples.count, peak * 32767.0, gaps, missing * 1000 / 48000)
}

struct Cfg {
    let name: String
    let subdev: Bool
    let clock: Bool
    let drift: Bool
    let setProps: Bool
    let streamUsage: Bool
}

let configs = [
    Cfg(name: "tap-only drift=1", subdev: false, clock: false, drift: true, setProps: false, streamUsage: false),
    Cfg(name: "tap-only drift=0", subdev: false, clock: false, drift: false, setProps: false, streamUsage: false),
    Cfg(name: "tap-only drift=1 setProps", subdev: false, clock: false, drift: true, setProps: true, streamUsage: false),
    Cfg(name: "tap-only drift=0 clock=uid", subdev: false, clock: true, drift: false, setProps: false, streamUsage: false),
    Cfg(name: "subdev drift=1 streamUsage", subdev: true, clock: false, drift: true, setProps: false, streamUsage: true),
    Cfg(name: "subdev drift=0 streamUsage", subdev: true, clock: false, drift: false, setProps: false, streamUsage: true),
]

var dev: AudioDeviceID = 0
_ = getProp(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, &dev)
let uid = getUID(dev)
var devRate: Float64 = 0
var devBuf: UInt32 = 0
_ = getProp(dev, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, &devRate)
_ = getProp(dev, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal, &devBuf)
print("DEFAULT DEV id=\(dev) uid=\(uid) rate=\(devRate) buf=\(devBuf)")

for cfg in configs {
    print("\n=== \(cfg.name) ===")
    for trial in 1...2 {
        let desc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        desc.deviceUID = uid
        desc.stream = 0
        desc.isPrivate = true
        desc.muteBehavior = .unmuted
        var tapID: AudioObjectID = 0
        let stTap = AudioHardwareCreateProcessTap(desc, &tapID)
        var fmt = AudioStreamBasicDescription()
        var stFmt: OSStatus = -1
        for _ in 0..<25 {
            stFmt = getProp(tapID, kAudioTapPropertyFormat, kAudioObjectPropertyScopeGlobal, &fmt)
            if stFmt == 0 { break }
            usleep(2000)
        }
        var aggDict: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Probe",
            kAudioAggregateDeviceUIDKey: "probe.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: desc.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: cfg.drift ? 1 : 0,
            ]],
        ]
        if cfg.subdev {
            aggDict[kAudioAggregateDeviceMainSubDeviceKey] = uid
            aggDict[kAudioAggregateDeviceIsStackedKey] = 0
            aggDict[kAudioAggregateDeviceSubDeviceListKey] = [[kAudioSubDeviceUIDKey: uid]]
        } else if cfg.clock {
            aggDict[kAudioAggregateDeviceClockDeviceKey] = uid
        }
        var aggID: AudioObjectID = 0
        let stAgg = AudioHardwareCreateAggregateDevice(aggDict as CFDictionary, &aggID)
        var stRate: OSStatus = 0, stBuf: OSStatus = 0
        if cfg.setProps && stAgg == 0 {
            var r = fmt.mSampleRate
            stRate = setProp(aggID, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, &r)
            var b = devBuf > 0 ? devBuf : 512
            stBuf = setProp(aggID, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal, &b)
        }
        var aggRate: Float64 = 0, aggBuf: UInt32 = 0
        _ = getProp(aggID, kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, &aggRate)
        _ = getProp(aggID, kAudioDevicePropertyBufferFrameSize, kAudioObjectPropertyScopeGlobal, &aggBuf)

        let lock = NSLock()
        var phase = 1
        var p1: [Float] = [], p2: [Float] = []
        var cbs = 0, zeroCbs = 0, lastNBufs = 0, lastCh = 0, lastBytes = 0
        var ioID: AudioDeviceIOProcID?
        let q = DispatchQueue(label: "probe.io")
        let stIO = AudioDeviceCreateIOProcIDWithBlock(&ioID, aggID, q) { _, inData, _, _, _ in
            let abl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inData))
            lock.lock()
            cbs += 1
            lastNBufs = abl.count
            if abl.count > 0 {
                let buf = abl[abl.count - 1]
                lastCh = Int(buf.mNumberChannels)
                lastBytes = Int(buf.mDataByteSize)
                if let ptr = buf.mData, buf.mNumberChannels > 0 {
                    let frames = Int(buf.mDataByteSize) / (4 * Int(buf.mNumberChannels))
                    let fptr = ptr.assumingMemoryBound(to: Float.self)
                    var anyNZ = false
                    for f in 0..<frames {
                        let v = fptr[f * Int(buf.mNumberChannels)]
                        if abs(v) > 1e-4 { anyNZ = true }
                        if phase == 1 { p1.append(v) } else if phase == 2 { p2.append(v) }
                    }
                    if !anyNZ { zeroCbs += 1 }
                }
            }
            lock.unlock()
        }
        var stUsage: OSStatus = 0
        if cfg.streamUsage && stIO == 0, let io = ioID {
            var sAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
            var sSize: UInt32 = 0
            _ = AudioObjectGetPropertyDataSize(aggID, &sAddr, 0, nil, &sSize)
            let nStreams = Int(sSize) / MemoryLayout<AudioStreamID>.size
            if nStreams >= 2 {
                let memSize = MemoryLayout<AudioHardwareIOProcStreamUsage>.size + (nStreams - 1) * MemoryLayout<UInt32>.size
                let raw = UnsafeMutableRawPointer.allocate(byteCount: memSize, alignment: 8)
                defer { raw.deallocate() }
                raw.storeBytes(of: io, as: AudioDeviceIOProcID.self)
                raw.storeBytes(of: UInt32(nStreams), toByteOffset: 8, as: UInt32.self)
                for idx in 0..<nStreams {
                    raw.storeBytes(of: UInt32(idx == nStreams - 1 ? 1 : 0), toByteOffset: 12 + idx * 4, as: UInt32.self)
                }
                var uAddr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyIOProcStreamUsage, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
                stUsage = AudioObjectSetPropertyData(aggID, &uAddr, 0, nil, UInt32(memSize), raw)
            }
        }
        let stStart = AudioDeviceStart(aggID, ioID)
        usleep(1_500_000)
        let dot = trial == 1 ? dotColor() : "-"
        usleep(500_000)
        lock.lock(); phase = 0; lock.unlock()
        usleep(2_000_000)
        lock.lock(); phase = 2; lock.unlock()
        usleep(2_000_000)
        lock.lock(); phase = 0; lock.unlock()
        if let io = ioID {
            _ = AudioDeviceStop(aggID, io)
            _ = AudioDeviceDestroyIOProcID(aggID, io)
        }
        if aggID != 0 { _ = AudioHardwareDestroyAggregateDevice(aggID) }
        if tapID != 0 { _ = AudioHardwareDestroyProcessTap(tapID) }
        print("  t\(trial): st(tap=\(stTap) fmt=\(stFmt) agg=\(stAgg) rate=\(stRate) buf=\(stBuf) io=\(stIO) use=\(stUsage) start=\(stStart)) fmt=\(Int(fmt.mSampleRate))Hz/\(fmt.mChannelsPerFrame)ch/0x\(String(fmt.mFormatFlags, radix:16)) agg=\(Int(aggRate))Hz/\(aggBuf) cbs=\(cbs) zcb=\(zeroCbs) nbuf=\(lastNBufs)/ch=\(lastCh)/b=\(lastBytes) dot=\(dot)")
        print("      p1: \(analyze(p1)) | p2: \(analyze(p2))")
        usleep(300_000)
    }
}
