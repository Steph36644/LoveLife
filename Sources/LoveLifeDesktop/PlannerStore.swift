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
    var selectedTaskID: Int64?
    var selectedTaskDetail: TaskDetailState?
    var reviewDraft = ""
    var goalTitleCache: [Int64: String] = [:]
    var includeArchivedCollections = false

    @ObservationIgnored private var refreshGeneration = 0
    @ObservationIgnored private var detailGeneration = 0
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

    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let previousReview = periodReview
        let previousDraft = reviewDraft
        do {
            let today = await service.todayString()
            let inbox = try await service.inboxTasks()
            let collections = try await service.listCollections(includeArchived: includeArchivedCollections)
            async let detail = loadDetail(id: selectedTaskID)

            var day: DayPlan?
            var period: PeriodPlan?
            var list: [TaskRecord] = []
            var review: PeriodRecord?
            var numbers: PeriodNumbers?

            switch selection {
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
            self.collections = collections
            dayPlan = day
            periodPlan = period
            listItems = list
            if case .list(let id) = selection { listItemsID = id } else { listItemsID = nil }
            periodReview = review
            periodNumbers = numbers
            if previousReview?.periodType == review?.periodType,
               previousReview?.periodKey == review?.periodKey,
               previousDraft != (previousReview?.reviewText ?? "") {
                reviewDraft = previousDraft
            } else {
                reviewDraft = review?.reviewText ?? ""
            }
            if let loadedDetail {
                selectedTaskDetail = loadedDetail.value
                if loadedDetail.wasNotFound { selectedTaskID = nil }
            }
            goalTitleCache = [:]
            isLoaded = true
            errorMessage = nil
            isShowingStaleData = false
        } catch {
            guard generation == refreshGeneration else { return }
            errorMessage = error.localizedDescription
            isShowingStaleData = hasVisibleCache
        }
    }

    func select(_ item: SidebarItem) async {
        guard item != selection else { return }
        guard await saveDirtyReviewIfNeeded() else { return }
        selection = item
        await refresh()
    }

    func selectTask(_ id: Int64?) async {
        guard id != selectedTaskID else { return }
        guard await saveDirtyReviewIfNeeded() else { return }
        selectedTaskID = id
        detailGeneration += 1
        let generation = detailGeneration
        guard let id else {
            selectedTaskDetail = nil
            return
        }
        do {
            let detail = try await makeDetail(id: id)
            guard generation == detailGeneration, selectedTaskID == id else { return }
            selectedTaskDetail = detail
        } catch PlannerError.notFound {
            guard generation == detailGeneration else { return }
            selectedTaskDetail = nil
            selectedTaskID = nil
        } catch {
            guard generation == detailGeneration else { return }
            setError(error.localizedDescription)
        }
    }

    func saveDirtyReviewIfNeeded() async -> Bool {
        guard let period = currentPeriod else { return true }
        let savedText = periodReview?.reviewText ?? ""
        guard periodReview != nil, reviewDraft != savedText else { return true }
        guard !isBusy else {
            setError("当前操作完成后才能保存复盘并切换")
            return false
        }
        isBusy = true
        defer { isBusy = false }
        do {
            periodReview = try await service.setReview(type: period.type, key: period.key, text: reviewDraft)
            errorMessage = nil
            return true
        } catch {
            setError(error.localizedDescription)
            return false
        }
    }

    func saveReview() async {
        guard let period = currentPeriod else { return }
        let text = reviewDraft
        await runMutation { service in
            _ = try await service.setReview(type: period.type, key: period.key, text: text)
        }
    }

    func clearReview() async {
        reviewDraft = ""
        await saveReview()
    }

    func runMutation(_ op: @escaping (PlannerService) async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await op(service)
            await refresh()
        } catch {
            setError(error.localizedDescription)
        }
    }

    func setError(_ message: String) {
        errorMessage = message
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
        collections.first { $0.id == id }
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
            for child in collections where child.parentID == current && !result.contains(child.id) {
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
