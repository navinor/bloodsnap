// Presses keys, moves the mouse and reads the clipboard, so CI can use the app like a person would.
// drive key 18 cmd shift, drive drag 10 10 200 100, drive click 5 5, drive type hello, drive board out, drive scene 100 120 400 300
import AppKit
import Carbon.HIToolbox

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

final class Quarters: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ r: NSRect) {
        let w = bounds.width / 2, h = bounds.height / 2
        let colors: [NSColor] = [.init(srgbRed: 1, green: 0, blue: 0, alpha: 1), .init(srgbRed: 0, green: 1, blue: 0, alpha: 1), .init(srgbRed: 0, green: 0, blue: 1, alpha: 1), .init(srgbRed: 1, green: 1, blue: 1, alpha: 1)]
        for i in 0..<4 {
            colors[i].setFill()
            NSRect(x: CGFloat(i % 2) * w, y: CGFloat(i / 2) * h, width: w, height: h).fill()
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
    w.contentView = Quarters()
    w.orderFrontRegardless()
    app.run()
default:
    print("unknown: \(args)")
    exit(2)
}
