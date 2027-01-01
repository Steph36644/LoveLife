import Foundation
import LoveLifeCore
import Observation

enum SidebarItem: Hashable {
    case inbox
    case day(String)
    case week(String)
    case month(String)
    case list(Int64)
}

struct TaskDetailState {
    var task: TaskRecord
    var goalActions: [TaskRecord]
    var subtasks: [TaskRecord]
    var history: [TaskEvent]
}

struct FolderNode: Identifiable {
    let collection: CollectionRecord
    var children: [FolderNode]

    var id: Int64 { collection.id }
}

enum DesktopDate {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func day(from date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func date(from day: String) -> Date {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    static func addingDays(_ day: String, _ count: Int) -> String {
        self.day(from: calendar.date(byAdding: .day, value: count, to: date(from: day)) ?? date(from: day))
    }

    static func addingMonths(_ month: String, _ count: Int) -> String {
        let day = month + "-01"
        let shifted = calendar.date(byAdding: .month, value: count, to: date(from: day)) ?? date(from: day)
        return String(self.day(from: shifted).prefix(7))
    }

    static func monday(containing day: String) -> String {
        let weekday = calendar.component(.weekday, from: date(from: day))
        return addingDays(day, -((weekday + 5) % 7))
    }

    static func month(containing day: String) -> String {
        String(day.prefix(7))
    }

    static func short(_ day: String?) -> String {
        guard let day else { return "未排日" }
        let parts = day.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), let date = Int(parts[2]) else { return day }
        return "\(month)月\(date)日"
    }

    static func schedule(start: String?, end: String?) -> String {
        guard let start else { return "未排日" }
        guard let end, end != start else { return short(start) }
        return "\(short(start))–\(short(end))"
    }

    static func longDay(_ day: String) -> String {
        let date = date(from: day)
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let weekday = calendar.component(.weekday, from: date)
        return "\(parts.year ?? 0)年\(parts.month ?? 0)月\(parts.day ?? 0)日 \(weekdays[weekday - 1])"
    }

    static func weekRange(_ monday: String) -> String {
        "\(short(monday))–\(short(addingDays(monday, 6)))"
    }

    static func monthTitle(_ month: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return month }
        return "\(parts[0])年\(parts[1])月"
    }
}

@MainActor
@Observable
final class PlannerStore {
    @ObservationIgnored let service: PlannerService

    var selection: SidebarItem
    var todayKey: String
    var isBusy = false
    var isLoadingSelection = false
    var isSavingReview = false
    var isInspectorPresented = false
    var isLoaded = false
    var errorMessage: String?
    var isShowingStaleData = false
    var inbox: [TaskRecord] = []
    var dayPlan: DayPlan?
    var periodPlan: PeriodPlan?
    var listItems: [TaskRecord] = []
    var periodReview: PeriodRecord?
    var periodNumbers: PeriodNumbers?
    var collections: [CollectionRecord] = []
    var allCollections: [CollectionRecord] = []
    var selectedTaskID: Int64?
    var selectedTaskDetail: TaskDetailState?
    var reviewDraft = ""
    var reviewDraftPeriod: PeriodType?
    var reviewDraftPeriodKey: String?
    var goalTitleCache: [Int64: String] = [:]
    var includeArchivedCollections = false

    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private var detailGeneration = 0
    @ObservationIgnored private var navigationGeneration = 0
    @ObservationIgnored private var reviewSaveGeneration = 0
    @ObservationIgnored private var reviewBaselineText = ""
    @ObservationIgnored private var loadedSelection: SidebarItem?
    private var listItemsID: Int64?

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        service = PlannerService(environment: environment)
        let today = DesktopDate.day(from: Date())
        todayKey = today
        selection = .day(today)
    }

    var currentPeriod: (type: PeriodType, key: String)? {
        switch selection {
        case .day(let key): (.day, key)
        case .week(let key): (.week, key)
        case .month(let key): (.month, key)
        case .inbox, .list: nil
        }
    }

    var hasVisibleCache: Bool {
        switch selection {
        case .inbox: isLoaded
        case .day(let key): dayPlan?.date == key
        case .week(let key): periodPlan?.periodType == .week && periodPlan?.periodKey == key
        case .month(let key): periodPlan?.periodType == .month && periodPlan?.periodKey == key
        case .list(let id): listItemsID == id
        }
    }

    var hasDirtyReview: Bool {
        reviewDraftPeriod != nil && reviewDraftPeriodKey != nil && reviewDraft != reviewBaselineText
    }

    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let refreshingSelection = selection
        let detailID = selectedTaskID
        let expectedDetailGeneration = detailGeneration
        if loadedSelection != refreshingSelection { isLoadingSelection = true }
        do {
            let today = await service.todayString()
            let inbox = try await service.inboxTasks()
            let allCollections = try await service.listCollections(includeArchived: true)
            async let detail = loadDetail(id: detailID)

            var day: DayPlan?
            var period: PeriodPlan?
            var list: [TaskRecord] = []
            var review: PeriodRecord?
            var numbers: PeriodNumbers?

            switch refreshingSelection {
            case .inbox:
                break
            case .day(let key):
                day = try await service.dayPlan(date: key)
                review = try await service.periodRecord(type: .day, key: key)
            case .week(let key):
                period = try await service.weekPlan(containing: key)
                review = try await service.periodRecord(type: .week, key: key)
                numbers = try await service.periodNumbers(type: .week, key: key)
            case .month(let key):
                period = try await service.monthPlan(month: key)
                review = try await service.periodRecord(type: .month, key: key)
                numbers = try await service.periodNumbers(type: .month, key: key)
            case .list(let id):
                list = try await service.listTasks(listID: id)
            }

            let loadedDetail = try await detail
            guard generation == refreshGeneration else { return }
            todayKey = today
            self.inbox = inbox
            self.allCollections = allCollections
            collections = includeArchivedCollections ? allCollections : allCollections.filter { !$0.archived }
            dayPlan = day
            periodPlan = period
            listItems = list
            if case .list(let id) = refreshingSelection { listItemsID = id } else { listItemsID = nil }
            updateReview(record: review)
            periodReview = review
            periodNumbers = numbers
            if detailGeneration == expectedDetailGeneration, detailID == selectedTaskID,
               let loadedDetail {
                selectedTaskDetail = loadedDetail.value
                if loadedDetail.wasNotFound {
                    selectedTaskID = nil
                    isInspectorPresented = false
                }
            }
            goalTitleCache = [:]
            isLoaded = true
            loadedSelection = refreshingSelection
            isLoadingSelection = false
            errorMessage = nil
            isShowingStaleData = false
        } catch {
            guard generation == refreshGeneration else { return }
            isLoadingSelection = false
            errorMessage = error.localizedDescription
            isShowingStaleData = hasVisibleCache
        }
    }

    func select(_ item: SidebarItem) async {
        guard item != selection else { return }
        navigationGeneration += 1
        let generation = navigationGeneration
        guard await saveDirtyReviewIfNeeded(), generation == navigationGeneration else { return }
        selection = item
        isLoadingSelection = true
        await refresh()
    }

    func selectTask(_ id: Int64?) async {
        guard let id else {
            detailGeneration += 1
            selectedTaskID = nil
            selectedTaskDetail = nil
            isInspectorPresented = false
            return
        }
        if id == selectedTaskID {
            isInspectorPresented = true
            return
        }
        guard await saveDirtyReviewIfNeeded() else { return }
        detailGeneration += 1
        let generation = detailGeneration
        isInspectorPresented = true
        do {
            let detail = try await makeDetail(id: id)
            guard generation == detailGeneration else { return }
            selectedTaskID = id
            selectedTaskDetail = detail
        } catch PlannerError.notFound {
            guard generation == detailGeneration else { return }
            selectedTaskID = nil
            selectedTaskDetail = nil
            isInspectorPresented = false
        } catch {
            guard generation == detailGeneration else { return }
            setError(error.localizedDescription)
        }
    }

    func setInspectorPresented(_ presented: Bool) {
        isInspectorPresented = presented
    }

    @discardableResult
    func saveDirtyReviewIfNeeded() async -> Bool {
        guard hasDirtyReview else { return true }
        return await writeReview(text: reviewDraft)
    }

    @discardableResult
    func saveReview() async -> Bool {
        guard reviewDraftPeriod != nil, reviewDraftPeriodKey != nil else { return false }
        return await writeReview(text: reviewDraft)
    }

    @discardableResult
    func clearReview() async -> Bool {
        guard reviewDraftPeriod != nil, reviewDraftPeriodKey != nil else { return false }
        return await writeReview(text: "")
    }

    @discardableResult
    func runMutation(_ op: @escaping (PlannerService) async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            try await op(service)
            await refresh()
            return true
        } catch {
            setError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func deleteTask(id: Int64) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        do {
            _ = try await service.deleteTask(id: id)
            goalTitleCache[id] = nil
            if selectedTaskID == id {
                await selectTask(nil)
            }
            await refresh()
            return true
        } catch {
            setError(error.localizedDescription)
            return false
        }
    }

    func setError(_ message: String) {
        errorMessage = message
        isShowingStaleData = false
    }

    func clearError() {
        errorMessage = nil
        isShowingStaleData = false
    }

    func goalTitle(for id: Int64) async -> String? {
        if let title = goalTitleCache[id] { return title }
        guard let record = try? await service.task(id: id) else { return nil }
        goalTitleCache[id] = record.title
        return record.title
    }

    func linkedActions(goalID: Int64) async throws -> [TaskRecord] {
        try await service.linkedActions(goalID: goalID)
    }

    func collection(id: Int64) -> CollectionRecord? {
        allCollections.first { $0.id == id }
    }

    func folderTree() -> [FolderNode] {
        func nodes(parent: Int64?) -> [FolderNode] {
            collections
                .filter { $0.parentID == parent }
                .sorted { ($0.position, $0.id) < ($1.position, $1.id) }
                .map { FolderNode(collection: $0, children: nodes(parent: $0.id)) }
        }
        return nodes(parent: nil)
    }

    func descendants(of id: Int64) -> Set<Int64> {
        var result: Set<Int64> = [id]
        var pending = [id]
        while let current = pending.popLast() {
            for child in allCollections where child.parentID == current && !result.contains(child.id) {
                result.insert(child.id)
                pending.append(child.id)
            }
        }
        return result
    }

    func moveDay(by amount: Int) async {
        guard case .day(let key) = selection else { return }
        await select(.day(DesktopDate.addingDays(key, amount)))
    }

    func moveWeek(by amount: Int) async {
        guard case .week(let key) = selection else { return }
        await select(.week(DesktopDate.addingDays(key, amount * 7)))
    }

    func moveMonth(by amount: Int) async {
        guard case .month(let key) = selection else { return }
        await select(.month(DesktopDate.addingMonths(key, amount)))
    }

    private func writeReview(text: String) async -> Bool {
        guard let type = reviewDraftPeriod, let key = reviewDraftPeriodKey else { return false }
        reviewSaveGeneration += 1
        let generation = reviewSaveGeneration
        isSavingReview = true
        do {
            let record = try await service.setReview(type: type, key: key, text: text)
            guard generation == reviewSaveGeneration else { return true }
            isSavingReview = false
            if reviewDraftPeriod == type, reviewDraftPeriodKey == key {
                reviewDraft = text
                reviewBaselineText = text
                if periodReview?.periodType == type, periodReview?.periodKey == key {
                    periodReview = record
                }
            }
            errorMessage = nil
            return true
        } catch {
            guard generation == reviewSaveGeneration else { return false }
            isSavingReview = false
            setError(error.localizedDescription)
            return false
        }
    }

    private func updateReview(record: PeriodRecord?) {
        guard let record else {
            reviewDraft = ""
            reviewDraftPeriod = nil
            reviewDraftPeriodKey = nil
            reviewBaselineText = ""
            return
        }
        let isSamePeriod = reviewDraftPeriod == record.periodType && reviewDraftPeriodKey == record.periodKey
        let preserveDraft = isSamePeriod && hasDirtyReview
        reviewDraftPeriod = record.periodType
        reviewDraftPeriodKey = record.periodKey
        if !preserveDraft { reviewDraft = record.reviewText }
        reviewBaselineText = record.reviewText
    }

    private func makeDetail(id: Int64) async throws -> TaskDetailState {
        let task = try await service.task(id: id)
        let actions = try await service.linkedActions(goalID: id)
        let subtasks = try await service.subtasks(parentID: id)
        let history = try await service.history(taskID: id)
        return TaskDetailState(task: task, goalActions: actions, subtasks: subtasks, history: history)
    }

    private func loadDetail(id: Int64?) async throws -> (value: TaskDetailState?, wasNotFound: Bool)? {
        guard let id else { return (nil, false) }
        do {
            return (try await makeDetail(id: id), false)
        } catch PlannerError.notFound {
            return (nil, true)
        }
    }
}
