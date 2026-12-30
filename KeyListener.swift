// Sends key presses from any app to the pet on this Mac only. Nothing is saved.
import Cocoa

let sock = socket(AF_INET, SOCK_DGRAM, 0)
var addr = sockaddr_in()
addr.sin_family = sa_family_t(AF_INET)
addr.sin_port = in_port_t(UInt16(47800).bigEndian)
addr.sin_addr.s_addr = inet_addr("127.0.0.1")

func send(_ msg: String) {
    let bytes = Array(msg.utf8)
    withUnsafePointer(to: &addr) { p in
        p.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            _ = sendto(sock, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
}

// macOS key codes (US layout positions)
let names: [Int64: String] = [
    0:"A", 11:"B", 8:"C", 2:"D", 14:"E", 3:"F", 5:"G", 4:"H", 34:"I", 38:"J", 40:"K", 37:"L", 46:"M",
    45:"N", 31:"O", 35:"P", 12:"Q", 15:"R", 1:"S", 17:"T", 32:"U", 9:"V", 13:"W", 7:"X", 16:"Y", 6:"Z",
    29:"0", 18:"1", 19:"2", 20:"3", 21:"4", 23:"5", 22:"6", 26:"7", 28:"8", 25:"9",
    49:"Space", 36:"Enter", 51:"Backspace", 48:"Tab", 53:"Escape",
    27:"Minus", 24:"Equal", 33:"BracketLeft", 30:"BracketRight", 42:"BackSlash",
    41:"Semicolon", 39:"Apostrophe", 43:"Comma", 47:"Period", 44:"Slash", 50:"QuoteLeft",
    123:"Left", 124:"Right", 125:"Down", 126:"Up",
    56:"Shift", 60:"RShift", 59:"Ctrl", 62:"RCtrl", 58:"Alt", 61:"RAlt", 55:"Meta", 54:"RMeta", 57:"CapsLock"
]
let modifiers: [String: CGEventFlags] = [
    "Shift": .maskShift, "Ctrl": .maskControl, "Alt": .maskAlternate,
    "Meta": .maskCommand, "CapsLock": .maskAlphaShift,
    "RShift": .maskShift, "RCtrl": .maskControl, "RAlt": .maskAlternate, "RMeta": .maskCommand
]

var tap: CFMachPort?
let callback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
    } else if let name = names[event.getIntegerValueField(.keyboardEventKeycode)] {
        if type == .flagsChanged {
            if let flag = modifiers[name] { send((event.flags.contains(flag) ? "d:" : "u:") + name) }
        } else if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            send((type == .keyDown ? "d:" : "u:") + name)
        }
    }
    return Unmanaged.passUnretained(event)
}

if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }

let mask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .listenOnly,
                        eventsOfInterest: mask, callback: callback, userInfo: nil)
guard let t = tap else {
    print("No permission. Allow it in System Settings > Privacy & Security > Input Monitoring, then run again.")
    exit(1)
}
CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, t, 0), .commonModes)
CGEvent.tapEnable(tap: t, enable: true)
print("Listening. Press Ctrl+C to stop.")
CFRunLoopRun()
