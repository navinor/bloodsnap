// Presses keys, moves the mouse and reads the clipboard, so CI can use the app like a person would.
// drive key 18 cmd shift, drive drag 10 10 200 100, drive click 5 5, drive type hello, drive board out, drive scene 100 120 400 300
import AppKit
import AVFoundation
import Carbon
import CoreAudio
import ScreenCaptureKit

let args = Array(CommandLine.arguments.dropFirst())
func number(_ i: Int) -> Double { Double(args[i])! }
func pause(_ ms: UInt32) { usleep(ms * 1000) }

func mouse(_ type: CGEventType, _ x: Double, _ y: Double) {
    CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: CGPoint(x: x, y: y), mouseButton: .left)!.post(tap: .cghidEventTap)
    pause(25)
}

func key(_ code: Int, _ flags: CGEventFlags) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: down)!
        e.flags = flags
        e.post(tap: .cghidEventTap)
        pause(25)
    }
}

// The app's own windows on the screen, with their level.
func appWindows() -> [(level: Int, frame: CGRect)] {
    (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]])
        .filter { ($0["kCGWindowOwnerName"] as? String)?.lowercased() == "bloodsnap" }
        .map { ($0["kCGWindowLayer"] as! Int, CGRect(dictionaryRepresentation: $0["kCGWindowBounds"] as! CFDictionary)!) }
}

func screens() -> [CGRect] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 8), n: UInt32 = 0
    CGGetActiveDisplayList(8, &ids, &n)
    return ids.prefix(Int(n)).map(CGDisplayBounds)
}

// Tells pictures apart by a line of pixels through the middle of the test window.
func line(_ row: UnsafeMutableRawPointer, _ from: Int, _ to: Int) -> Int {
    var sum = 0
    for x in from..<to { sum = sum &* 31 &+ Int(row.load(fromByteOffset: x * 4, as: UInt32.self)) }
    return sum
}

// ScreenCaptureKit with the app's settings and nothing behind it, to see what this machine can deliver.
// With a file, it also encodes the test window at a steady rate like the app, and counts only the pictures that got into the video.
final class Probe: NSObject, SCStreamOutput {
    var stream: SCStream?
    var frames = 0, different = 0, last = 0, first = 0.0, span = 0.0
    let queue = DispatchQueue(label: "probe")
    var writer: AVAssetWriter?, input: AVAssetWriterInput?, adaptor: AVAssetWriterInputPixelBufferAdaptor?, timer: DispatchSourceTimer?
    var newest: CVPixelBuffer?, began = 0.0, tick = 0
    func start(_ display: SCDisplay, _ pace: Int32, _ file: String?) {
        let look = SCStreamConfiguration()
        look.width = display.width
        look.height = display.height
        look.queueDepth = 6
        look.minimumFrameInterval = CMTime(value: 1, timescale: pace)
        if let file { encode(look, pace, URL(fileURLWithPath: file)) }
        stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: look, delegate: nil)
        try! stream!.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        stream!.startCapture { error in if let error { print(error); exit(1) } }
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
        if writer != nil { newest = pixels } else { count(pixels, 270, 100, CMSampleBufferGetPresentationTimeStamp(sample).seconds) }
    }
    func encode(_ look: SCStreamConfiguration, _ pace: Int32, _ file: URL) {
        look.sourceRect = CGRect(x: 100, y: 120, width: 400, height: 300)
        look.width = 400
        look.height = 300
        try? FileManager.default.removeItem(at: file)
        writer = try! AVAssetWriter(url: file, fileType: .mp4)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 400, AVVideoHeightKey: 300])
        input!.expectsMediaDataInRealTime = true
        writer!.add(input!)
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input!, sourcePixelBufferAttributes: nil)
        if !writer!.startWriting() { print(writer!.error!); exit(1) }
        writer!.startSession(atSourceTime: .zero)
        timer = DispatchSource.makeTimerSource(flags: .strict, queue: queue)
        timer!.schedule(deadline: .now(), repeating: 1.0 / Double(pace), leeway: .nanoseconds(0))
        timer!.setEventHandler { [self] in
            guard let newest else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if began == 0 { began = now }
            let due = Int((now - began) * Double(pace))
            if frames > 0 && due <= tick || !input!.isReadyForMoreMediaData { return }
            tick = due
            if !adaptor!.append(newest, withPresentationTime: CMTime(value: Int64(due), timescale: pace)) { print(writer!.error!); exit(1) }
            count(newest, 150, 0, now)
        }
        timer!.resume()
    }
    func count(_ pixels: CVPixelBuffer, _ row: Int, _ left: Int, _ time: Double) {
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        let sum = line(CVPixelBufferGetBaseAddress(pixels)! + row * CVPixelBufferGetBytesPerRow(pixels), left, left + 400)
        CVPixelBufferUnlockBaseAddress(pixels, .readOnly)
        if frames == 0 { first = time }
        span = time - first
        frames += 1
        if sum != last { different += 1 }
        last = sum
    }
}

final class Quarters: NSView {
    var isMoving = false
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) {
        let w = bounds.width / 2, h = bounds.height / 2
        let colors: [NSColor] = [.init(srgbRed: 1, green: 0, blue: 0, alpha: 1), .init(srgbRed: 0, green: 1, blue: 0, alpha: 1), .init(srgbRed: 0, green: 0, blue: 1, alpha: 1), .init(srgbRed: 1, green: 1, blue: 1, alpha: 1)]
        for i in 0..<4 {
            colors[i].setFill()
            NSRect(x: CGFloat(i % 2) * w, y: CGFloat(i / 2) * h, width: w, height: h).fill()
        }
        // The bar's place is the time: one point for 10 ms, and 400 points are 4 s.
        if isMoving {
            NSColor.black.setFill()
            NSRect(x: CGFloat(Int(Date().timeIntervalSince1970 * 100) % 400), y: 0, width: 8, height: bounds.height).fill()
        }
    }
}

switch args[0] {
case "key":
    var flags: CGEventFlags = []
    if args.contains("cmd") { flags.insert(.maskCommand) }
    if args.contains("shift") { flags.insert(.maskShift) }
    if args.contains("option") { flags.insert(.maskAlternate) }
    if args.contains("control") { flags.insert(.maskControl) }
    key(Int(args[1])!, flags)
case "move":
    mouse(.mouseMoved, number(1), number(2))
case "click":
    mouse(.mouseMoved, number(1), number(2))
    mouse(.leftMouseDown, number(1), number(2))
    mouse(.leftMouseUp, number(1), number(2))
case "drag":
    let a = (number(1), number(2)), b = (number(3), number(4))
    mouse(.mouseMoved, a.0, a.1)
    mouse(.leftMouseDown, a.0, a.1)
    for i in 1...10 { mouse(.leftMouseDragged, a.0 + (b.0 - a.0) * Double(i) / 10, a.1 + (b.1 - a.1) * Double(i) / 10) }
    if !args.contains("hold") { mouse(.leftMouseUp, b.0, b.1) }
case "release":
    mouse(.leftMouseUp, number(1), number(2))
case "type":
    for c in args[1].utf16 {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)!
            var unit = c
            e.keyboardSetUnicodeString(stringLength: 1, unicodeString: &unit)
            e.flags = []
            e.post(tap: .cghidEventTap)
            pause(20)
        }
    }
case "board":
    let board = NSPasteboard.general
    print("types: \((board.types ?? []).map(\.rawValue))")
    if let files = board.readObjects(forClasses: [NSURL.self]) as? [URL], !files.isEmpty { print("files: \(files.map(\.path))") }
    if let png = board.data(forType: .png), let image = NSBitmapImageRep(data: png) {
        try! png.write(to: URL(fileURLWithPath: args[1]))
        print("picture: \(image.pixelsWide) x \(image.pixelsHigh)")
    }
case "pixels":
    let image = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: args[1])))!
    for i in stride(from: 2, to: args.count - 1, by: 2) {
        let c = image.colorAt(x: Int(args[i])!, y: Int(args[i + 1])!)!
        print("\(args[i]),\(args[i + 1]): \(Int(c.redComponent * 255 + 0.5)) \(Int(c.greenComponent * 255 + 0.5)) \(Int(c.blueComponent * 255 + 0.5))")
    }
case "count":
    let image = NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: args[1])))!
    let want = [number(6), number(7), number(8)], reach = number(9)
    var found = 0
    for y in Int(args[3])!..<Int(args[3])! + Int(args[5])! {
        for x in Int(args[2])!..<Int(args[2])! + Int(args[4])! {
            let c = image.colorAt(x: x, y: y)!
            let is_near = zip([c.redComponent, c.greenComponent, c.blueComponent], want).allSatisfy { abs($0 * 255 - $1) <= reach }
            if is_near { found += 1 }
        }
    }
    print(found)
case "gif":
    let gif = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
    let first = CGImageSourceCreateImageAtIndex(gif, 0, nil)!
    print("\(first.width)x\(first.height) \(CGImageSourceGetCount(gif))")
case "movie":
    let asset = AVURLAsset(url: URL(fileURLWithPath: args[1]))
    let reader = try! AVAssetReader(asset: asset)
    let pictures = AVAssetReaderTrackOutput(track: asset.tracks(withMediaType: .video)[0], outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    let sounds = asset.tracks(withMediaType: .audio).first.map { AVAssetReaderTrackOutput(track: $0, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false]) }
    reader.add(pictures)
    if let sounds { reader.add(sounds) }
    reader.startReading()
    var frames = 0, different = 0, last = 0, peak = 0, changed = 0.0, still = 0.0
    var places: [(time: Double, x: Int)] = [], end = 0.0
    while let sample = pictures.copyNextSampleBuffer() {
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        let base = CVPixelBufferGetBaseAddress(pixels)!, pitch = CVPixelBufferGetBytesPerRow(pixels)
        let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
        let sum = line(base + h / 2 * pitch, 0, w)
        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        still = max(still, time - changed)
        if frames == 0 || sum != last {
            different += 1
            changed = time
        }
        last = sum
        // Where the moving bar is, in points, if the video shows the whole test window and nothing else. The codec blurs it where the colors meet.
        let scale = max(1, (w + 2) / 400), row = base + h * 3 / 4 * pitch
        if abs(w - 400 * scale) <= 2, let x = (0..<w).first(where: { x in (0..<3).allSatisfy { row.load(fromByteOffset: x * 4 + $0, as: UInt8.self) < 60 } }) { places.append((time, x / scale)) }
        end = time
        if frames == 0 || frames == 30 {
            let image = CIContext().createCGImage(CIImage(cvPixelBuffer: pixels), from: CGRect(x: 0, y: 0, width: w, height: h))!
            try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "-\(frames).png"))
        }
        CVPixelBufferUnlockBaseAddress(pixels, .readOnly)
        frames += 1
    }
    while let sample = sounds?.copyNextSampleBuffer() {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
        var values = [Int16](repeating: 0, count: CMBlockBufferGetDataLength(block) / 2)
        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: values.count * 2, destination: &values)
        peak = max(peak, values.map { abs(Int($0)) }.max() ?? 0)
    }
    if reader.status != .completed { exit(1) }
    // Something can cover the bar in the first or the last picture, so its place there comes from the nearest one that shows it.
    func place(_ seen: (time: Double, x: Int)?, _ time: Double) -> Int {
        guard let seen else { return -1 }
        return ((seen.x + Int(((time - seen.time) * 100).rounded())) % 400 + 400) % 400
    }
    let track = asset.tracks(withMediaType: .video)[0]
    let code = CMFormatDescriptionGetMediaSubType(track.formatDescriptions[0] as! CMFormatDescription)
    let codec = String(bytes: [24, 16, 8, 0].map { UInt8((code >> $0) & 255) }, encoding: .ascii)!
    print("\(Int(track.naturalSize.width))x\(Int(track.naturalSize.height)) \(track.timeRange.duration.seconds) \(frames) \(different) \(peak) \(codec) \(max(still, track.timeRange.duration.seconds - changed)) \(place(places.first, 0)) \(place(places.last, end))")
case "gaps":
    let asset = AVURLAsset(url: URL(fileURLWithPath: args[1]))
    guard let track = asset.tracks(withMediaType: .audio).first else { print(-1); exit(0) }
    let reader = try! AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: track, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVNumberOfChannelsKey: 1, AVSampleRateKey: 48000])
    reader.add(out)
    reader.startReading()
    var samples: [Int16] = []
    while let sample = out.copyNextSampleBuffer() {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
        var values = [Int16](repeating: 0, count: CMBlockBufferGetDataLength(block) / 2)
        CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: values.count * 2, destination: &values)
        samples.append(contentsOf: values)
    }
    if reader.status != .completed { exit(1) }
    let trim = 9600
    var missing = 0, run = 0
    if samples.count > trim * 2 {
        for v in samples[trim..<(samples.count - trim)] {
            if abs(Int(v)) < 700 { run += 1 } else {
                if run >= 8 { missing += run }
                run = 0
            }
        }
        if run >= 8 { missing += run }
    }
    print(missing * 1000 / 48000)
case "await":
    let start = Date()
    while Date().timeIntervalSince(start) < 15 {
        if appWindows().contains(where: { w in w.level == 1000 && screens().contains(w.frame) }) {
            print("overlay up after \(Int(Date().timeIntervalSince(start) * 1000)) ms")
            pause(400)
            exit(0)
        }
        pause(5)
    }
    print("no overlay after 15 s")
    exit(1)
case "allow", "refuse":
    let questions = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]).filter { $0["kCGWindowOwnerName"] as? String == "UserNotificationCenter" }
    guard let front = questions.first else { exit(1) }
    let box = CGRect(dictionaryRepresentation: front["kCGWindowBounds"] as! CFDictionary)!
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { mouse(type, box.minX + box.width * (args[0] == "allow" ? 0.73 : 0.27), box.maxY - 29) }
case "wander":
    for i in 0..<Int(args[1])! {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: 100 + i * 7 % 700, y: 100 + i * 3 % 500), mouseButton: .left)!.post(tap: .cghidEventTap)
        pause(20)
    }
case "memory":
    var use = rusage_info_v4()
    let code = withUnsafeMutablePointer(to: &use) {
        $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(Int32(args[1])!, RUSAGE_INFO_V4, $0) }
    }
    if code != 0 { exit(1) }
    print(String(format: "%.1f", Double(use.ri_phys_footprint) / 1_048_576))
case "now":
    print(Date().timeIntervalSince1970)
// An input method is enabled first, then its mode is enabled and chosen.
case "layout":
    for name in args.dropFirst() {
        let full = name.contains(".") ? name : "com.apple.keylayout.\(name)"
        let list = TISCreateInputSourceList([kTISPropertyInputSourceID as String: full] as CFDictionary, true).takeRetainedValue() as! [TISInputSource]
        if list.isEmpty || TISEnableInputSource(list[0]) != noErr { exit(1) }
        if name == args.last && TISSelectInputSource(list[0]) != noErr { exit(1) }
    }
    pause(1000)
    print(Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(TISCopyCurrentKeyboardInputSource().takeRetainedValue(), kTISPropertyInputSourceID)!).takeUnretainedValue())
case "sound":
    var size: UInt32 = 0
    var ask = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    let system = AudioObjectID(kAudioObjectSystemObject)
    AudioObjectGetPropertyDataSize(system, &ask, 0, nil, &size)
    var devices = [AudioObjectID](repeating: 0, count: Int(size) / 4)
    AudioObjectGetPropertyData(system, &ask, 0, nil, &size, &devices)
    var done = false
    for device in devices {
        var name: Unmanaged<CFString>?
        size = 8
        ask.mSelector = kAudioObjectPropertyName
        AudioObjectGetPropertyData(device, &ask, 0, nil, &size, &name)
        let title = name!.takeRetainedValue() as String
        print("sound device: \(title)")
        if title != args[1] { continue }
        for purpose in [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice] {
            ask.mSelector = purpose
            var chosen = device
            if AudioObjectSetPropertyData(system, &ask, 0, nil, 4, &chosen) != noErr { exit(1) }
        }
        done = true
    }
    if !done { exit(1) }
case "differ":
    let pair = [args[1], args[2]].map { NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: $0)))! }
    var found = 0
    for y in Int(args[4])!..<Int(args[4])! + Int(args[6])! {
        for x in Int(args[3])!..<Int(args[3])! + Int(args[5])! { if pair[0].colorAt(x: x, y: y)! != pair[1].colorAt(x: x, y: y)! { found += 1 } }
    }
    print(found)
case "probe":
    let probe = Probe()
    SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { content, _ in probe.start(content!.displays[0], Int32(args[2])!, args.count > 3 ? args[3] : nil) }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: number(1) + 1))
    print("\(probe.frames) \(probe.different) \(probe.span)")
// When the recorder's bar appears.
case "bar":
    for _ in 0..<3000 {
        if appWindows().contains(where: { w in w.level == 1000 && !screens().contains(w.frame) }) {
            print(Date().timeIntervalSince1970)
            exit(0)
        }
        pause(5)
    }
    exit(1)
case "windows":
    for w in CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]] {
        print("\(w["kCGWindowOwnerName"] ?? "?") level \(w["kCGWindowLayer"]!) \(w["kCGWindowBounds"]!)".replacingOccurrences(of: "\n", with: " "))
    }
case "scene":
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let top = NSScreen.screens[0].frame.height
    let w = NSWindow(contentRect: NSRect(x: number(1), y: top - number(2) - number(4), width: number(3), height: number(4)), styleMask: [.borderless], backing: .buffered, defer: false)
    w.colorSpace = .sRGB
    let view = Quarters()
    w.contentView = view
    w.orderFrontRegardless()
    let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "steady pictures")
    defer { ProcessInfo.processInfo.endActivity(awake) }
    if args.contains("moving") {
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in
            view.isMoving = true
            view.needsDisplay = true
        }
    }
    app.run()
default:
    print("unknown: \(args)")
    exit(2)
}
