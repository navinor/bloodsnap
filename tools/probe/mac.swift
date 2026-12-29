import AppKit
import AVFoundation
import CoreAudio
import ScreenCaptureKit

func device(_ want: String) -> AudioObjectID? {
    var size: UInt32 = 0
    var ask = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    let system = AudioObjectID(kAudioObjectSystemObject)
    AudioObjectGetPropertyDataSize(system, &ask, 0, nil, &size)
    var all = [AudioObjectID](repeating: 0, count: Int(size) / 4)
    AudioObjectGetPropertyData(system, &ask, 0, nil, &size, &all)
    ask.mSelector = kAudioObjectPropertyName
    for d in all {
        var name: CFString = "" as CFString
        size = 8
        AudioObjectGetPropertyData(d, &ask, 0, nil, &size, &name)
        if name as String == want { return d }
    }
    return nil
}

func play(_ hz: Double, _ name: String) {
    let engine = AVAudioEngine()
    var to = device(name)!
    AudioUnitSetProperty(engine.outputNode.audioUnit!, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &to, 4)
    let form = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
    var i = 0.0
    let tone = AVAudioSourceNode(format: form) { _, _, n, list in
        for k in 0..<Int(n) {
            for b in UnsafeMutableAudioBufferListPointer(list) { b.mData!.assumingMemoryBound(to: Float.self)[k] = Float(0.2 * sin(2 * Double.pi * hz * i / 48000)) }
            i += 1
        }
        return noErr
    }
    engine.attach(tone)
    engine.connect(tone, to: engine.mainMixerNode, format: form)
    try! engine.start()
    NSApplication.shared.setActivationPolicy(.accessory)
    let item = CommandLine.arguments.count > 4 ? NSStatusBar.system.statusItem(withLength: 40) : nil
    item?.button?.title = "EQ"
    NSApplication.shared.run()
}

final class Ear: NSObject, SCStreamOutput {
    var heard: [Float] = []
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of kind: SCStreamOutputType) {
        guard kind == .audio, let block = b.dataBuffer else { return }
        var part = [Float](repeating: 0, count: block.dataLength / 4)
        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: part.count * 4, destination: &part)
        heard += part[0..<part.count / 2]
    }
}

func listen(_ title: String, without id: String?) async throws {
    let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    let gone = all.applications.filter { $0.bundleIdentifier == id }
    let filter = id == nil
        ? SCContentFilter(display: all.displays[0], excludingWindows: [])
        : SCContentFilter(display: all.displays[0], excludingApplications: gone, exceptingWindows: [])
    let look = SCStreamConfiguration()
    look.width = 2
    look.height = 2
    look.capturesAudio = true
    look.sampleRate = 48000
    look.channelCount = 2
    let ear = Ear()
    let s = SCStream(filter: filter, configuration: look, delegate: nil)
    try s.addStreamOutput(ear, type: .audio, sampleHandlerQueue: DispatchQueue(label: "ear"))
    try await s.startCapture()
    try await Task.sleep(nanoseconds: 3_000_000_000)
    try await s.stopCapture()
    let x = Array(ear.heard.suffix(48000))
    func level(_ hz: Double) -> String {
        var re = 0.0
        var im = 0.0
        for (i, v) in x.enumerated() {
            re += Double(v) * cos(2 * Double.pi * hz * Double(i) / 48000)
            im += Double(v) * sin(2 * Double.pi * hz * Double(i) / 48000)
        }
        let size = 2 * (re * re + im * im).squareRoot() / Double(max(x.count, 1))
        return String(format: "%.1f dB", 20 * log10(max(size, 1e-6) / 0.2))
    }
    print("\(title): \(ear.heard.count) samples, 440 Hz \(level(440)), 1000 Hz \(level(1000)), apps left out: \(gone.count)")
}

let args = CommandLine.arguments
if args[1] == "play" {
    play(Double(args[2])!, args[3])
} else {
    try await listen(args[2], without: args.count > 3 ? args[3] : nil)
}
