import Foundation

/// Process-wide per-file lock serializing read-modify-write transactions across actor instances.
final class CanonicalFileLockRegistry:
    // SAFETY: Mutable lock dictionary is synchronized by registryLock.
    @unchecked Sendable
{
    static let shared = CanonicalFileLockRegistry()
    private let registryLock = NSLock()
    private var locks: [String: NSRecursiveLock] = [:]

    func lock(for file: URL) -> NSRecursiveLock {
        let key = Self.canonicalPath(for: file)
        registryLock.lock()
        defer { registryLock.unlock() }
        if let existing = locks[key] {
            return existing
        }
        let created = NSRecursiveLock()
        locks[key] = created
        return created
    }

    static func canonicalPath(for file: URL) -> String {
        let standardized = file.standardizedFileURL
        var missing: [String] = []
        var current = standardized
        let fileManager = FileManager.default
        while !fileManager.fileExists(atPath: current.path) {
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            missing.append(current.lastPathComponent)
            current = parent
        }
        var resolved = current.resolvingSymlinksInPath().standardizedFileURL
        for component in missing.reversed() {
            resolved.appendPathComponent(component)
        }
        return resolved.path
    }
}
