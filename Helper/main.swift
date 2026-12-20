import AppKit

// Firefox starts this short-lived helper once per click. A committed import survives
// even if the app wasn't running or macOS delays the notification.
func readExact(_ count: Int) throws -> Data {
    var data = Data()
    while data.count < count {
        guard let chunk = try FileHandle.standardInput.read(upToCount: count - data.count), !chunk.isEmpty
        else { throw CocoaError(.fileReadCorruptFile) }
        data.append(chunk)
    }
    return data
}

func capture() throws -> [String: Any] {
    guard CommandLine.arguments.dropFirst().last == LibraryPaths.extensionID else {
        return ["ok":false, "error":"Unexpected Firefox extension ID."]
    }
    let size = Int(try readExact(4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
    guard (1...4_194_304).contains(size),
          let json = try JSONSerialization.jsonObject(with: readExact(size)) as? [String: Any] else {
        return ["ok":false, "error":"Invalid capture data."]
    }
    func value(_ name: String) -> String { (json[name] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    let paper = Paper(title: value("title"), authors: json["authors"] as? [String] ?? [],
                      abstract: value("abstract"), journal: value("journal"), year: value("year"),
                      volume: value("volume"), number: value("number"), pages: value("pages"),
                      doi: value("doi"), url: value("url"), arxiv: value("arxiv"),
                      publisher: value("publisher"), month: value("month"),
                      type: value("type").isEmpty ? "article" : value("type"), key: value("key"))
    guard !paper.title.isEmpty else { return ["ok":false, "error":"No paper title was found."] }
    let store = try LibraryPaths.openStore()
    let result = try store.ingest([paper], capture: true)[0]
    #if !TESTING
    if NSRunningApplication.runningApplications(withBundleIdentifier: LibraryPaths.bundleID).isEmpty {
        let app = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        let launched = DispatchSemaphore(value: 0)
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { _, _ in launched.signal() }
        _ = launched.wait(timeout: .now() + 1)
    }
    DistributedNotificationCenter.default().postNotificationName(LibraryPaths.captured, object: nil, userInfo: nil, deliverImmediately: true)
    #endif
    return ["ok":true, "action":result.action, "title":String(result.title.prefix(2048))]
}

let response: [String: Any]
do { response = try capture() }
catch { response = ["ok":false, "error":error.localizedDescription] }
let bytes = try JSONSerialization.data(withJSONObject: response)
var count = UInt32(bytes.count)
var frame = Data(bytes: &count, count: 4)
frame.append(bytes)
try FileHandle.standardOutput.write(contentsOf: frame)
