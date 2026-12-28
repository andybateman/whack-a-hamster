import Foundation

/// The score to beat, kept in a small file. It only ever goes up, unlike the hamsters.
struct Best {
    let file: URL
    static let usual = Best(file: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Whack-a-Hamster/best"))

    var score: Int { (try? String(contentsOf: file, encoding: .utf8)).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0 }

    /// Back to nothing. Everyone deserves a clean slate.
    func reset() { try? FileManager.default.removeItem(at: file) }

    /// True if it's a new best.
    func save(_ new: Int) -> Bool {
        guard new > score else { return false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? "\(new)\n".write(to: file, atomically: true, encoding: .utf8)
        return true
    }
}

/// What the ground looks like, remembered for next time. In page button order: left goes towards the light, right to the dark side.
enum Mode: String, CaseIterable {
    case light, random, dark

    private static let file = Best.usual.file.deletingLastPathComponent().appendingPathComponent("look")
    static var saved: Mode { (try? String(contentsOf: file, encoding: .utf8)).flatMap { Mode(rawValue: $0) } ?? .random }
    func save() {
        try? FileManager.default.createDirectory(at: Mode.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? rawValue.write(to: Mode.file, atomically: true, encoding: .utf8)
    }
}
