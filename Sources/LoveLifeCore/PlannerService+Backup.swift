import Darwin
import Foundation
import SQLite3

extension PlannerService {
    public func makeBackup(toDirectory directory: String) throws -> BackupInfo {
        try writeBackup(toDirectory: directory, fileNamePrefix: "LoveLife")
    }

    internal func writeBackup(toDirectory directory: String, fileNamePrefix: String) throws -> BackupInfo {
        guard directory.hasPrefix("/"), !directory.contains("\0") else {
            throw PlannerError.invalidDirectory
        }
        let fileManager = FileManager.default
        let directoryURL = URL(fileURLWithPath: directory, isDirectory: true)
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: directory, isDirectory: &isDirectory) {
            guard isDirectory.boolValue, fileManager.isWritableFile(atPath: directory) else {
                throw PlannerError.storageUnavailable
            }
        } else {
            do {
                try fileManager.createDirectory(
                    at: directoryURL, withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
            } catch {
                throw PlannerError.storageUnavailable
            }
        }

        let createdAt = now()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        let targetURL = try reserveBackupFile(
            in: directoryURL, stamp: formatter.string(from: createdAt), fileNamePrefix: fileNamePrefix
        )

        do {
            let source = try openStore()
            try SQLiteStore.writeNewBackupFile(from: source.db, toFileURL: targetURL)
            try SQLiteStore.validateBackupFile(
                at: targetURL, expectedSchemaRange: 1...SQLiteStore.migrations.count
            )
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: targetURL.path)
            try removeEmptySidecars(at: targetURL.path)
            let sourceStatus = try source.status()
            let attributes = try fileManager.attributesOfItem(atPath: targetURL.path)
            let sizeBytes = (attributes[.size] as? NSNumber)?.int64Value ?? 0
            return BackupInfo(
                fileName: targetURL.lastPathComponent, path: targetURL.path,
                sizeBytes: sizeBytes, schemaVersion: sourceStatus.schemaVersion,
                taskCount: sourceStatus.taskCount, createdAt: createdAt
            )
        } catch {
            removeBackupArtifacts(at: targetURL)
            throw PlannerError.storageUnavailable
        }
    }

    public func restoreBackup(fromFile file: String) throws -> RestoreResult {
        guard file.hasPrefix("/"), !file.contains("\0") else {
            throw PlannerError.invalidDirectory
        }
        let fileManager = FileManager.default
        let backupURL = URL(fileURLWithPath: file)
        guard fileManager.fileExists(atPath: file),
              let values = try? backupURL.resourceValues(forKeys: [.isRegularFileKey]),
              values.isRegularFile == true,
              let attributes = try? fileManager.attributesOfItem(atPath: file),
              (attributes[.size] as? NSNumber)?.int64Value ?? 0 > 0 else {
            throw PlannerError.invalidBackup
        }
        try SQLiteStore.validateBackupFile(
            at: backupURL, expectedSchemaRange: 1...SQLiteStore.migrations.count
        )

        let mainURL = try databaseURL.get()
        let parentURL = mainURL.deletingLastPathComponent()
        do {
            try fileManager.createDirectory(
                at: parentURL, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }
        let temporaryURL = parentURL.appendingPathComponent(
            ".\(UUID().uuidString).restore-tmp.sqlite"
        )
        do {
            try fileManager.copyItem(at: backupURL, to: temporaryURL)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporaryURL.path)
        } catch {
            removeBackupArtifacts(at: temporaryURL)
            throw PlannerError.storageUnavailable
        }

        do {
            try restoreFromTempCopy(tmpURL: temporaryURL)
        } catch {
            removeBackupArtifacts(at: temporaryURL)
            throw error
        }
        removeBackupArtifacts(at: temporaryURL)

        let fresh = try openStore()
        try fresh.withStatement("PRAGMA foreign_key_check") { statement in
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
        return RestoreResult(
            status: try fresh.status(), restoredFromFileName: backupURL.lastPathComponent
        )
    }

    internal func restoreFromTempCopy(tmpURL: URL) throws {
        let temporaryStore: SQLiteStore
        do {
            temporaryStore = try SQLiteStore(url: tmpURL)
            try temporaryStore.validateRestoredBackupSchema()
        } catch {
            throw PlannerError.invalidBackup
        }
        let liveStore = try openStore()
        try temporaryStore.backup(to: liveStore)
    }

    private func reserveBackupFile(
        in directory: URL, stamp: String, fileNamePrefix: String
    ) throws -> URL {
        var counter = 0
        while true {
            let suffix = counter == 0 ? "" : "-\(counter)"
            let target = directory.appendingPathComponent("\(fileNamePrefix)-\(stamp)\(suffix).sqlite")
            let descriptor = open(target.path, O_CREAT | O_EXCL | O_WRONLY, 0o600)
            if descriptor >= 0 {
                guard close(descriptor) == 0 else {
                    removeBackupArtifacts(at: target)
                    throw PlannerError.storageUnavailable
                }
                return target
            }
            if errno == EEXIST {
                counter += 1
                continue
            }
            throw PlannerError.storageUnavailable
        }
    }

    private func removeEmptySidecars(at path: String) throws {
        let fileManager = FileManager.default
        let walPath = path + "-wal"
        if fileManager.fileExists(atPath: walPath) {
            let attributes = try fileManager.attributesOfItem(atPath: walPath)
            guard (attributes[.size] as? NSNumber)?.int64Value == 0 else {
                throw PlannerError.storageUnavailable
            }
            try fileManager.removeItem(atPath: walPath)
        }
        if fileManager.fileExists(atPath: path + "-shm") {
            try fileManager.removeItem(atPath: path + "-shm")
        }
    }

    private func removeBackupArtifacts(at url: URL) {
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(atPath: url.path + "-wal")
        try? FileManager.default.removeItem(atPath: url.path + "-shm")
    }
}
