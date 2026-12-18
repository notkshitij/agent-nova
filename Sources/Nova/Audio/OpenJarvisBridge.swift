#if PERSONAL && OPENJARVIS
import Foundation

enum OpenJarvisBridge {
    // The dev build runs the fixed adapter with stdin/stdout, never a shell command.
    static func interpret(_ payload: Data) async throws -> [String:String] {
        guard let path = ProcessInfo.processInfo.environment["NOVA_PROJECT_ROOT"] else {
            throw CocoaError(.fileNoSuchFile)
        }
        let root = URL(fileURLWithPath:path,isDirectory:true)
        let process = Process()
        let input = Pipe(), output = Pipe()
        process.executableURL = root.appendingPathComponent(".build/jarvis/.venv/bin/python")
        process.arguments = ["-I",root.appendingPathComponent("Integration/OpenJarvis/interpret.py").path]
        process.standardInput = input
        process.standardOutput = output
        process.environment = ["PATH":"/usr/bin:/bin","HOME":root.appendingPathComponent(".build/jarvis/home").path,"NO_PROXY":"127.0.0.1"]
        try Task.checkCancellation()
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        try input.fileHandleForWriting.write(contentsOf:payload)
        try input.fileHandleForWriting.close()
        let deadline = ContinuousClock.now + .seconds(24)
        while process.isRunning {
            guard ContinuousClock.now < deadline else { throw URLError(.timedOut) }
            try await Task.sleep(for:.milliseconds(40))
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else { throw URLError(.cannotParseResponse) }
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        return try JSONDecoder().decode([String:String].self,from:data)
    }
}
#endif
