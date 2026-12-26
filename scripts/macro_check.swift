// Führt Makros der gebauten App aus und listet auf, welche Fenster und Prozesse
// dadurch erscheinen. Aufruf: macro_check PFAD_ZUM_PROGRAMM
import AppKit

setbuf(stdout, nil)
let binary = CommandLine.arguments[1]

func shell(_ command: String) -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
    process.arguments = ["-c", command]
    let output = Pipe()
    process.standardOutput = output
    try! process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

func snapshot() -> Set<String> {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
    var found = Set(list.map { "\($0["kCGWindowOwnerName"] ?? "?")/\($0["kCGWindowName"] ?? "")" })
    if shell("pgrep -x screencapture") != "" { found.insert("Prozess screencapture") }
    return found
}

/// Hält ⌘ wie bei einer echten Geste und lässt nach einer halben Sekunde los.
func command(down: Bool) {
    let event = CGEvent(
        keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: 55, keyDown: down)!
    event.type = .flagsChanged
    event.flags = down ? .maskCommand : []
    event.post(tap: .cghidEventTap)
}

func check(_ kind: String) {
    let before = snapshot()
    command(down: true)
    let process = Process()
    process.executableURL = URL(fileURLWithPath: binary)
    process.arguments = ["--demo", kind]
    try! process.run()
    usleep(1_200_000)
    command(down: false)
    usleep(3_000_000)
    print("\(kind): neu \(snapshot().subtracting(before).sorted())")
    process.terminate()
    for down in [true, false] {
        CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)!.post(tap: .cghidEventTap)
    }
    _ = shell("killall screencapture screencaptureui Notes")
    usleep(500_000)
}

for kind in [
    "screenshotArea", "screenshotTools", "quickNote", "spotlight", "controlCenter",
    "notifications",
] { check(kind) }
