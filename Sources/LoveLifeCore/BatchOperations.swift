import Foundation

private struct BatchAbort: Error {
    let items: [BatchItemResult]
}

extension PlannerService {
    public func applyBatch(_ request: BatchRequest) throws -> BatchResult {
        let supported: Set<String> = ["reschedule", "complete", "reopen", "cancel", "setGoal", "setList"]
        guard !request.operations.isEmpty, request.operations.count <= 500,
              request.operations.allSatisfy({ supported.contains($0.op) }) else {
            throw PlannerError.invalidBatch
        }

        switch (request.mode, request.dryRun) {
        case (.atomic, false):
            return try applyAtomic(request.operations)
        case (.bestEffort, false):
            return try applyBestEffort(request.operations)
        case (.atomic, true), (.bestEffort, true):
            return try simulate(request.operations)
        }
    }

    private func applyAtomic(_ operations: [BatchOperation]) throws -> BatchResult {
        do {
            return try withStoreTransaction { store, calendar, nowSeconds in
                var staged: [BatchItemResult] = []
                for index in operations.indices {
                    let operation = operations[index]
                    try store.execute("SAVEPOINT sp_\(index)")
                    do {
                        let record = try runOne(
                            operation, store: store, cal: calendar, nowSec: nowSeconds
                        )
                        try store.execute("RELEASE SAVEPOINT sp_\(index)")
                        staged.append(BatchItemResult(
                            index: index, taskID: operation.taskID,
                            status: "applied", revision: record.revision
                        ))
                    } catch {
                        try rollbackSavepoint("sp_\(index)", store: store)
                        guard let plannerError = error as? PlannerError,
                              plannerError.exitCode == 2 else { throw error }
                        staged.append(try failedItem(
                            index: index, operation: operation, error: plannerError, store: store
                        ))
                        for remaining in operations.indices where remaining > index {
                            staged.append(BatchItemResult(
                                index: remaining, taskID: operations[remaining].taskID,
                                status: "notExecuted"
                            ))
                        }
                        throw BatchAbort(items: staged)
                    }
                }
                return BatchResult(committed: true, dryRun: false, results: staged)
            }
        } catch let abort as BatchAbort {
            let finalItems = abort.items.map { item in
                item.status == "failed" ? item : BatchItemResult(
                    index: item.index, taskID: item.taskID, status: "notExecuted"
                )
            }
            return BatchResult(committed: false, dryRun: false, results: finalItems)
        }
    }

    private func applyBestEffort(_ operations: [BatchOperation]) throws -> BatchResult {
        var items: [BatchItemResult] = []
        for index in operations.indices {
            let operation = operations[index]
            do {
                let record = try withStoreTransaction { store, calendar, nowSeconds in
                    do {
                        return try runOne(operation, store: store, cal: calendar, nowSec: nowSeconds)
                    } catch let error as PlannerError where error.exitCode == 2 {
                        let failed = try failedItem(
                            index: index, operation: operation, error: error, store: store
                        )
                        throw BatchAbort(items: [failed])
                    }
                }
                items.append(BatchItemResult(
                    index: index, taskID: operation.taskID,
                    status: "applied", revision: record.revision
                ))
            } catch let abort as BatchAbort {
                items.append(contentsOf: abort.items)
            }
        }
        return BatchResult(committed: false, dryRun: false, results: items)
    }

    private func simulate(_ operations: [BatchOperation]) throws -> BatchResult {
        do {
            return try withStoreTransaction { store, calendar, nowSeconds in
                var staged: [BatchItemResult] = []
                for index in operations.indices {
                    let operation = operations[index]
                    try store.execute("SAVEPOINT sp_\(index)")
                    do {
                        _ = try runOne(
                            operation, store: store, cal: calendar, nowSec: nowSeconds
                        )
                        try store.execute("RELEASE SAVEPOINT sp_\(index)")
                        staged.append(BatchItemResult(
                            index: index, taskID: operation.taskID, status: "planned"
                        ))
                    } catch {
                        try rollbackSavepoint("sp_\(index)", store: store)
                        guard let plannerError = error as? PlannerError,
                              plannerError.exitCode == 2 else { throw error }
                        staged.append(try failedItem(
                            index: index, operation: operation, error: plannerError, store: store
                        ))
                    }
                }
                throw BatchAbort(items: staged)
            }
        } catch let abort as BatchAbort {
            return BatchResult(committed: false, dryRun: true, results: abort.items)
        }
    }

    private func rollbackSavepoint(_ name: String, store: SQLiteStore) throws {
        do {
            try store.execute("ROLLBACK TO SAVEPOINT \(name)")
            try store.execute("RELEASE SAVEPOINT \(name)")
        } catch {
            throw PlannerError.storageUnavailable
        }
    }

    private func failedItem(
        index: Int,
        operation: BatchOperation,
        error: PlannerError,
        store: SQLiteStore
    ) throws -> BatchItemResult {
        let current = error == .conflict ? try store.fetchTaskRow(id: operation.taskID) : nil
        let message: String
        if error == .conflict, let expected = operation.expectedRevision, let current {
            message = "版本冲突：期望版本 \(expected)，当前版本 \(current.revision)。"
        } else {
            message = error.localizedDescription
        }
        return BatchItemResult(
            index: index, taskID: operation.taskID, status: "failed",
            code: error.cliCode, message: message, revision: current?.revision
        )
    }

    private func runOne(
        _ op: BatchOperation,
        store: SQLiteStore,
        cal: CivilCalendar,
        nowSec: Int64
    ) throws -> TaskRecord {
        let current = try store.requireTask(id: op.taskID)
        if let expected = op.expectedRevision, current.revision != expected {
            throw PlannerError.conflict
        }

        switch op.op {
        case "reschedule":
            return try rescheduleIn(
                store: store, calendar: cal, now: nowSec,
                id: op.taskID, start: op.start, end: op.end
            )
        case "complete":
            return try completeIn(store: store, calendar: cal, now: nowSec, id: op.taskID)
        case "reopen":
            return try reopenIn(store: store, calendar: cal, now: nowSec, id: op.taskID)
        case "cancel":
            return try cancelIn(store: store, calendar: cal, now: nowSec, id: op.taskID)
        case "setGoal":
            return try setGoalIn(
                store: store, calendar: cal, now: nowSec,
                taskID: op.taskID, goalID: op.goalID
            )
        case "setList":
            return try setTaskListIn(
                store: store, calendar: cal, now: nowSec,
                taskID: op.taskID, listID: op.listID
            )
        default:
            throw PlannerError.invalidBatch
        }
    }
}
