// Presses keys, moves the mouse and reads the clipboard, so CI can use the app like a person would.
// drive key 18 cmd shift, drive drag 10 10 200 100, drive click 5 5, drive type hello, drive board out, drive scene 100 120 400 300
import AppKit
import AVFoundation
import Carbon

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

final class Quarters: NSView {
    var step = 0
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) {
        let w = bounds.width / 2, h = bounds.height / 2
        let colors: [NSColor] = [.init(srgbRed: 1, green: 0, blue: 0, alpha: 1), .init(srgbRed: 0, green: 1, blue: 0, alpha: 1), .init(srgbRed: 0, green: 0, blue: 1, alpha: 1), .init(srgbRed: 1, green: 1, blue: 1, alpha: 1)]
        for i in 0..<4 {
            colors[i].setFill()
            NSRect(x: CGFloat(i % 2) * w, y: CGFloat(i / 2) * h, width: w, height: h).fill()
        }
        if step > 0 {
            NSColor.black.setFill()
            NSRect(x: CGFloat(step * 4 % Int(bounds.width)), y: 0, width: 8, height: bounds.height).fill()
        }
    }
}

switch args[0] {
case "key":
    var flags: CGEventFlags = []
    if args.contains("cmd") { flags.insert(.maskCommand) }
    if args.contains("shift") { flags.insert(.maskShift) }
    if args.contains("option") { flags.insert(.maskAlternate) }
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
    var frames = 0, different = 0, last = 0, peak = 0
    while let sample = pictures.copyNextSampleBuffer() {
        guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
        CVPixelBufferLockBaseAddress(pixels, .readOnly)
        let base = CVPixelBufferGetBaseAddress(pixels)!, pitch = CVPixelBufferGetBytesPerRow(pixels)
        let w = CVPixelBufferGetWidth(pixels), h = CVPixelBufferGetHeight(pixels)
        var sum = 0
        for x in 0..<w { sum = sum &* 31 &+ Int(base.load(fromByteOffset: h / 2 * pitch + x * 4, as: UInt32.self)) }
        if frames == 0 || sum != last { different += 1 }
        last = sum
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
    let track = asset.tracks(withMediaType: .video)[0]
    print("\(Int(track.naturalSize.width))x\(Int(track.naturalSize.height)) \(track.timeRange.duration.seconds) \(frames) \(different) \(peak)")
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
case "allow":
    let questions = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]]).filter { $0["kCGWindowOwnerName"] as? String == "UserNotificationCenter" }
    guard let front = questions.first else { exit(1) }
    let box = CGRect(dictionaryRepresentation: front["kCGWindowBounds"] as! CFDictionary)!
    for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] { mouse(type, box.minX + box.width * 0.73, box.maxY - 29) }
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
case "layout":
    let look = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(args[1])"] as CFDictionary
    let list = TISCreateInputSourceList(look, true).takeRetainedValue() as! [TISInputSource]
    if list.isEmpty || TISEnableInputSource(list[0]) != noErr || TISSelectInputSource(list[0]) != noErr { exit(1) }
    pause(500)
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
    if args.contains("moving") {
        Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { _ in
            view.step += 1
            view.needsDisplay = true
        }
    }
    app.run()
default:
    print("unknown: \(args)")
    exit(2)
}
