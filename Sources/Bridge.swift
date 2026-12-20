import Foundation

enum LibraryPaths {
    static let host = "org.lattice.citations"
    static let extensionID = "capture@lattice.local"
    static let bundleID = "org.lattice.Lattice"
    static let captured = Notification.Name("org.lattice.citations.captured")
    static var support: URL {
        #if TESTING
        if let path = ProcessInfo.processInfo.environment["LATTICE_TEST_HOME"] {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        #endif
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    static var library: URL { support.appendingPathComponent("Lattice", isDirectory: true) }
    static func openStore() throws -> Store {
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        return try Store(url: library.appendingPathComponent("Library.sqlite"))
    }

    static func registerFirefox() throws {
        let folder = support.appendingPathComponent("Mozilla/NativeMessagingHosts", isDirectory: true)
        let file = folder.appendingPathComponent(host + ".json")
        let path = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/LatticeCapture").path
        guard FileManager.default.isExecutableFile(atPath: path) else { throw CocoaError(.fileNoSuchFile) }
        let manifest: [String: Any] = [
            "name": host, "description": "Save references in Lattice", "path": path,
            "type": "stdio", "allowed_extensions": [extensionID]
        ]
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        if (try? Data(contentsOf: file)) != data {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        }
    }
}
