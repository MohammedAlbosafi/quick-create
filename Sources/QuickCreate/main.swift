import AppKit
import QuickCreateCore

// `Quick Create --write-samples <folder>` writes one of each built-in type and exits.
// Used to verify generated files with external parsers and real apps.
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--write-samples"), i + 1 < args.count {
    let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let creator = ItemCreator()
    var failed = false
    for type in BuiltInType.allCases {
        let name = (try? FileNaming.resolve("Sample \(type.rawValue)", fileExtension: type.fileExtension,
                                             isFolder: type == .folder).get()) ?? "Sample"
        do {
            let url = try creator.create(.builtIn(type), finalName: name, in: dir)
            print(url.path)
        } catch {
            failed = true
            FileHandle.standardError.write(Data("\(name): \(error)\n".utf8))
        }
    }
    exit(failed ? 1 : 0)
}

// Menu bar utility: no Dock icon (LSUIElement in Info.plist, and accessory policy here
// so running the bare executable behaves the same as the bundled app).
let application = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
