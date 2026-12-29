import AppKit
import AVFoundation
import CoreAudio
import ScreenCaptureKit

setbuf(stdout, nil)
let system = AudioObjectID(kAudioObjectSystemObject)
let global = kAudioObjectPropertyScopeGlobal

func ids(_ o: AudioObjectID, _ what: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = global) -> [AudioObjectID] {
    var at = AudioObjectPropertyAddress(mSelector: what, mScope: scope, mElement: 0)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(o, &at, 0, nil, &size) == noErr, size > 0 else { return [] }
    var out = [AudioObjectID](repeating: 0, count: Int(size) / 4)
    return AudioObjectGetPropertyData(o, &at, 0, nil, &size, &out) == noErr ? out : []
}

func number(_ o: AudioObjectID, _ what: AudioObjectPropertySelector) -> UInt32 { ids(o, what).first ?? 0 }

func words(_ o: AudioObjectID, _ what: AudioObjectPropertySelector) -> String {
    var at = AudioObjectPropertyAddress(mSelector: what, mScope: global, mElement: 0)
    var out: CFString = "" as CFString
    var size: UInt32 = 8
    return AudioObjectGetPropertyData(o, &at, 0, nil, &size, &out) == noErr ? out as String : "?"
}

func device(_ want: String) -> AudioObjectID { ids(system, kAudioHardwarePropertyDevices).first { words($0, kAudioObjectPropertyName) == want } ?? number(system, kAudioHardwarePropertyDefaultOutputDevice) }

func list() {
    print("   default output: \(words(number(system, kAudioHardwarePropertyDefaultOutputDevice), kAudioObjectPropertyName))")
    print("   devices: \(ids(system, kAudioHardwarePropertyDevices).map { words($0, kAudioObjectPropertyName) })")
    print("   taps that others can see: \(ids(system, kAudioHardwarePropertyTapList).count)")
    for p in ids(system, kAudioHardwarePropertyProcessObjectList) {
        let hears = number(p, kAudioProcessPropertyIsRunningInput), plays = number(p, kAudioProcessPropertyIsRunningOutput)
        if hears + plays == 0 { continue }
        let from = ids(p, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeInput).map { words($0, kAudioObjectPropertyName) }
        let to = ids(p, kAudioProcessPropertyDevices, kAudioObjectPropertyScopeOutput).map { words($0, kAudioObjectPropertyName) }
        print("   process \(number(p, kAudioProcessPropertyPID)) \(words(p, kAudioProcessPropertyBundleID)) input \(hears) \(from) output \(plays) \(to)")
    }
}

func level(_ all: [Float], _ hz: Double) -> String {
    let x = Array(all.suffix(48000))
    var re = 0.0
    var im = 0.0
    for (i, v) in x.enumerated() {
        let turn: Double = 2 * Double.pi * hz * Double(i) / 48000
        re += Double(v) * cos(turn)
        im += Double(v) * sin(turn)
    }
    let size: Double = 2 * (re * re + im * im).squareRoot() / Double(max(x.count, 1))
    let ratio: Double = max(size, 1e-6) / 0.2
    return String(format: "%.0f", 20 * log10(ratio))
}

func report(_ title: String, _ x: [Float]) {
    print("   \(title): \(x.count) samples, player \(level(x, 440)) dB, equalizer's copy \(level(x, 1000)) dB, call \(level(x, 2500)) dB")
}

func tone(_ hz: Double, _ list: UnsafeMutablePointer<AudioBufferList>, _ at: inout Double) {
    let buffers = UnsafeMutableAudioBufferListPointer(list)
    var frames = 0
    for b in buffers {
        let n = Int(b.mNumberChannels)
        frames = Int(b.mDataByteSize) / 4 / max(n, 1)
        let to = b.mData!.assumingMemoryBound(to: Float.self)
        for k in 0..<frames {
            let turn: Double = 2 * Double.pi * hz * (at + Double(k)) / 48000
            let v = Float(0.2 * sin(turn))
            for c in 0..<n { to[k * n + c] = c < 2 ? v : 0 }
        }
    }
    at += Double(frames)
}

func must(_ code: OSStatus, _ what: String) { if code != noErr { print("   \(what) failed: \(code)") } }

var counters = [0.0, 0.0]
var heard: [Float] = []
let lock = NSLock()
var buffers = 0

var engines: [AVAudioEngine] = []

func play(_ hz: Double, _ to: AudioObjectID) {
    let engine = AVAudioEngine()
    var on = to
    must(AudioUnitSetProperty(engine.outputNode.audioUnit!, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &on, 4), "choosing the output")
    let form = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    let source = AVAudioSourceNode(format: form) { _, _, _, out in
        tone(hz, out, &counters[0])
        return noErr
    }
    engine.attach(source)
    engine.connect(source, to: engine.mainMixerNode, format: form)
    do { try engine.start() } catch { print("   playing failed: \(error)") }
    engines.append(engine)
}

func hearDevice(_ from: AudioObjectID) {
    let engine = AVAudioEngine()
    var on = from
    must(AudioUnitSetProperty(engine.inputNode.audioUnit!, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &on, 4), "choosing the input")
    engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: nil) { _, _ in buffers += 1 }
    do { try engine.start() } catch { print("   listening failed: \(error)") }
    engines.append(engine)
}

func process(_ bundle: String) -> [AudioObjectID] { ids(system, kAudioHardwarePropertyProcessObjectList).filter { words($0, kAudioProcessPropertyBundleID) == bundle } }

func tap(_ without: [AudioObjectID], mute: Bool, on output: AudioObjectID?) -> AudioObjectID {
    let what = CATapDescription(stereoGlobalTapButExcludeProcesses: without)
    what.isPrivate = true
    what.muteBehavior = mute ? .mutedWhenTapped : .unmuted
    var made = AudioObjectID(0)
    must(AudioHardwareCreateProcessTap(what, &made), "the tap")
    var look: [String: Any] = [
        kAudioAggregateDeviceNameKey: "probe", kAudioAggregateDeviceUIDKey: UUID().uuidString, kAudioAggregateDeviceIsPrivateKey: true,
        kAudioAggregateDeviceTapAutoStartKey: true,
        kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: what.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
    ]
    if let output {
        look[kAudioAggregateDeviceMainSubDeviceKey] = words(output, kAudioDevicePropertyDeviceUID)
        look[kAudioAggregateDeviceSubDeviceListKey] = [[kAudioSubDeviceUIDKey: words(output, kAudioDevicePropertyDeviceUID)]]
    }
    var whole = AudioObjectID(0)
    must(AudioHardwareCreateAggregateDevice(look as CFDictionary, &whole), "the aggregate device")
    return whole
}

func recordTap(_ title: String, _ leaveOut: [String]) {
    let gone = leaveOut.flatMap(process)
    let began = Date()
    let whole = tap(gone, mute: false, on: nil)
    var io: AudioDeviceIOProcID?
    must(AudioDeviceCreateIOProcIDWithBlock(&io, whole, nil) { _, input, _, _, _ in
        let all = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let b = all.last, let data = b.mData else { return }
        let n = Int(b.mNumberChannels)
        let from = data.assumingMemoryBound(to: Float.self)
        lock.lock()
        for k in 0..<Int(b.mDataByteSize) / 4 / max(n, 1) { heard.append(from[k * n]) }
        lock.unlock()
    }, "reading the tap")
    must(AudioDeviceStart(whole, io), "starting the tap")
    let took = Int(Date().timeIntervalSince(began) * 1000)
    Thread.sleep(forTimeInterval: 2.5)
    AudioDeviceStop(whole, io)
    lock.lock()
    report("\(title) (tap, \(gone.count) left out, open in \(took) ms)", heard)
    exit(0)
}

final class Ear: NSObject, SCStreamOutput {
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of kind: SCStreamOutputType) {
        guard kind == .audio, let block = b.dataBuffer else { return }
        var part = [Float](repeating: 0, count: block.dataLength / 4)
        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: part.count * 4, destination: &part)
        heard += part[0..<part.count / 2]
    }
}

func recordScreen(_ title: String) async throws {
    let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    let look = SCStreamConfiguration()
    look.width = 2
    look.height = 2
    look.capturesAudio = true
    look.sampleRate = 48000
    look.channelCount = 2
    let ear = Ear()
    let s = SCStream(filter: SCContentFilter(display: all.displays[0], excludingWindows: []), configuration: look, delegate: nil)
    try s.addStreamOutput(ear, type: .audio, sampleHandlerQueue: DispatchQueue(label: "ear"))
    try await s.startCapture()
    try await Task.sleep(nanoseconds: 2_500_000_000)
    try await s.stopCapture()
    report("\(title) (ScreenCaptureKit)", heard)
}

let args = CommandLine.arguments
switch args[1] {
case "play": play(Double(args[2])!, device(args[3]))
case "virtual":
    hearDevice(device(args[2]))
    play(1000, device(args[3]))
case "call":
    hearDevice(device(args[2]))
    play(2500, device(args[3]))
case "tapping":
    let me = ids(system, kAudioHardwarePropertyProcessObjectList).filter { number($0, kAudioProcessPropertyPID) == UInt32(getpid()) }
    let whole = tap(me, mute: true, on: number(system, kAudioHardwarePropertyDefaultOutputDevice))
    var io: AudioDeviceIOProcID?
    must(AudioDeviceCreateIOProcIDWithBlock(&io, whole, nil) { _, _, _, out, _ in tone(1000, out, &counters[1]) }, "the equalizer")
    must(AudioDeviceStart(whole, io), "starting the equalizer")
case "list":
    list()
    exit(0)
case "tap": recordTap(args[2], Array(args.dropFirst(3)))
default:
    Task {
        do { try await recordScreen(args[2]) } catch { print("   ScreenCaptureKit failed: \(error)") }
        exit(0)
    }
}
RunLoop.main.run()
