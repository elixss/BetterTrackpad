import Foundation

enum CommandLineTool {
    /// Startet ein Programm im Hintergrund und meldet auf dem Haupt-Thread, ob es geklappt hat.
    ///
    /// Wartet auf einem eigenen Thread statt über `terminationHandler`: Der wird nie
    /// aufgerufen, wenn das `Process`-Objekt vorher freigegeben wird.
    static func run(
        _ path: String, _ arguments: [String], completion: @escaping @MainActor (Bool) -> Void
    ) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        // `shortcuts` wartet sonst auf Eingaben, falls die App eine offene Pipe geerbt hat.
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        DispatchQueue.global(qos: .userInitiated).async {
            var succeeded = false
            if (try? process.run()) != nil {
                process.waitUntilExit()
                succeeded = process.terminationStatus == 0
            }
            DispatchQueue.main.async { [succeeded] in completion(succeeded) }
        }
    }
}
