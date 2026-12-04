import Foundation

/// A fresh temporary directory per test, removed on deinit.
final class TempDir {
    let url: URL

    init() {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuickCreateTests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        // Restore permissions in case a test made something read-only.
        _ = try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        if let e = FileManager.default.enumerator(atPath: url.path) {
            for case let p as String in e {
                _ = try? FileManager.default.setAttributes([.posixPermissions: 0o755],
                                                           ofItemAtPath: url.appendingPathComponent(p).path)
            }
        }
        try? FileManager.default.removeItem(at: url)
    }

    func file(_ name: String) -> URL { url.appendingPathComponent(name) }
}

@discardableResult
func run(_ tool: String, _ args: [String]) -> (status: Int32, output: String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    try! p.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: data, as: UTF8.self))
}

/// Lists entries in a ZIP using the system `zipinfo`.
func zipEntries(_ url: URL) -> [String] {
    run("/usr/bin/zipinfo", ["-1", url.path]).output
        .split(separator: "\n").map(String.init).filter { !$0.isEmpty }
}

/// Reads one entry from a ZIP using the system `unzip`.
func zipEntry(_ url: URL, _ name: String) -> Data {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
    // unzip treats [ ] * ? as wildcards; escape them to match the literal entry name.
    let escaped = name.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
    p.arguments = ["-p", url.path, escaped]
    let pipe = Pipe()
    p.standardOutput = pipe
    try! p.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return data
}
