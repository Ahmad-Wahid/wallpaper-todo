import Foundation
import SwiftUI

struct TodoItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var isCompleted: Bool = false
    var createdAt: Date = Date()
}

enum WallpaperTheme: String, CaseIterable, Identifiable {
    case midnight = "Midnight"
    case charcoal = "Charcoal"
    case forest = "Deep Forest"
    case aurora = "Aurora"
    case translucent = "Translucent"

    var id: String { rawValue }

    @ViewBuilder
    var backgroundView: some View {
        switch self {
        case .midnight:
            LinearGradient(
                colors: [Color(red: 0.06, green: 0.08, blue: 0.16), Color(red: 0.03, green: 0.04, blue: 0.09)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .charcoal:
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.12, blue: 0.14), Color(red: 0.07, green: 0.07, blue: 0.08)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .forest:
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.14, blue: 0.11), Color(red: 0.02, green: 0.06, blue: 0.05)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .aurora:
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.07, blue: 0.20), Color(red: 0.04, green: 0.14, blue: 0.18)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .translucent:
            Color.black.opacity(0.35)
        }
    }
}

@MainActor
@Observable
final class TodoStore {
    var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    var todosByDate: [String: [TodoItem]] = [:]
    var todosByWeek: [String: [TodoItem]] = [:]
    var theme: WallpaperTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: "WallpaperTheme")
        }
    }
    var isInteractive: Bool = true

    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d, yyyy"
        return formatter
    }()

    private let weekStartFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()

    private let weekEndFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter
    }()

    private var storageURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("WallpaperTodo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("todos.json")
    }

    private var weeklyStorageURL: URL {
        storageURL.deletingLastPathComponent().appendingPathComponent("weekly_todos.json")
    }

    init() {
        let savedTheme = UserDefaults.standard.string(forKey: "WallpaperTheme") ?? WallpaperTheme.midnight.rawValue
        self.theme = WallpaperTheme(rawValue: savedTheme) ?? .midnight
        load()
        loadWeekly()
    }

    var currentDateKey: String {
        dateFormatter.string(from: selectedDate)
    }

    var formattedSelectedDate: String {
        displayDateFormatter.string(from: selectedDate)
    }

    var isToday: Bool {
        Calendar.current.isDateInToday(selectedDate)
    }

    var currentTodos: [TodoItem] {
        todosByDate[currentDateKey] ?? []
    }

    var completedCount: Int {
        currentTodos.filter(\.isCompleted).count
    }

    var currentWeekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: selectedDate)?.start
            ?? Calendar.current.startOfDay(for: selectedDate)
    }

    var currentWeekKey: String {
        dateFormatter.string(from: currentWeekStart)
    }

    var isThisWeek: Bool {
        Calendar.current.isDate(selectedDate, equalTo: Date(), toGranularity: .weekOfYear)
    }

    var formattedSelectedWeek: String {
        let start = currentWeekStart
        let end = Calendar.current.date(byAdding: .day, value: 6, to: start) ?? start
        return "\(weekStartFormatter.string(from: start)) – \(weekEndFormatter.string(from: end))"
    }

    var currentWeekTodos: [TodoItem] {
        todosByWeek[currentWeekKey] ?? []
    }

    var weeklyCompletedCount: Int {
        currentWeekTodos.filter(\.isCompleted).count
    }

    func goToPreviousDay() {
        if let prev = Calendar.current.date(byAdding: .day, value: -1, to: selectedDate) {
            selectedDate = prev
        }
    }

    func goToNextDay() {
        if let next = Calendar.current.date(byAdding: .day, value: 1, to: selectedDate) {
            selectedDate = next
        }
    }

    func goToToday() {
        selectedDate = Calendar.current.startOfDay(for: Date())
    }

    func goToPreviousWeek() {
        if let prev = Calendar.current.date(byAdding: .weekOfYear, value: -1, to: selectedDate) {
            selectedDate = prev
        }
    }

    func goToNextWeek() {
        if let next = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: selectedDate) {
            selectedDate = next
        }
    }

    func addTodo(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = todosByDate[currentDateKey] ?? []
        list.append(TodoItem(title: trimmed))
        todosByDate[currentDateKey] = list
        save()
    }

    func toggleTodo(id: UUID) {
        guard var list = todosByDate[currentDateKey],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        list[index].isCompleted.toggle()
        todosByDate[currentDateKey] = list
        save()
    }

    func deleteTodo(id: UUID) {
        guard var list = todosByDate[currentDateKey] else { return }
        list.removeAll { $0.id == id }
        if list.isEmpty {
            todosByDate.removeValue(forKey: currentDateKey)
        } else {
            todosByDate[currentDateKey] = list
        }
        save()
    }

    func updateTodo(id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var list = todosByDate[currentDateKey],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        list[index].title = trimmed
        todosByDate[currentDateKey] = list
        save()
    }

    func moveTodo(id: UUID, direction: Int) {
        guard var list = todosByDate[currentDateKey],
              moveItem(id: id, direction: direction, in: &list) else { return }
        todosByDate[currentDateKey] = list
        save()
    }

    func moveTodo(fromIndex: Int, toIndex: Int) {
        guard var list = todosByDate[currentDateKey],
              moveItem(fromIndex: fromIndex, toIndex: toIndex, in: &list) else { return }
        todosByDate[currentDateKey] = list
        save()
    }

    func addWeeklyTodo(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = todosByWeek[currentWeekKey] ?? []
        list.append(TodoItem(title: trimmed))
        todosByWeek[currentWeekKey] = list
        saveWeekly()
    }

    func toggleWeeklyTodo(id: UUID) {
        guard var list = todosByWeek[currentWeekKey],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        list[index].isCompleted.toggle()
        todosByWeek[currentWeekKey] = list
        saveWeekly()
    }

    func deleteWeeklyTodo(id: UUID) {
        guard var list = todosByWeek[currentWeekKey] else { return }
        list.removeAll { $0.id == id }
        if list.isEmpty {
            todosByWeek.removeValue(forKey: currentWeekKey)
        } else {
            todosByWeek[currentWeekKey] = list
        }
        saveWeekly()
    }

    func updateWeeklyTodo(id: UUID, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var list = todosByWeek[currentWeekKey],
              let index = list.firstIndex(where: { $0.id == id }) else { return }
        list[index].title = trimmed
        todosByWeek[currentWeekKey] = list
        saveWeekly()
    }

    func moveWeeklyTodo(id: UUID, direction: Int) {
        guard var list = todosByWeek[currentWeekKey],
              moveItem(id: id, direction: direction, in: &list) else { return }
        todosByWeek[currentWeekKey] = list
        saveWeekly()
    }

    func moveWeeklyTodo(fromIndex: Int, toIndex: Int) {
        guard var list = todosByWeek[currentWeekKey],
              moveItem(fromIndex: fromIndex, toIndex: toIndex, in: &list) else { return }
        todosByWeek[currentWeekKey] = list
        saveWeekly()
    }

    private func moveItem(id: UUID, direction: Int, in list: inout [TodoItem]) -> Bool {
        guard let index = list.firstIndex(where: { $0.id == id }) else { return false }
        let targetIndex = index + direction
        guard list.indices.contains(targetIndex) else { return false }
        list.swapAt(index, targetIndex)
        return true
    }

    private func moveItem(fromIndex: Int, toIndex: Int, in list: inout [TodoItem]) -> Bool {
        guard list.indices.contains(fromIndex),
              list.indices.contains(toIndex),
              fromIndex != toIndex else { return false }
        let item = list.remove(at: fromIndex)
        list.insert(item, at: toIndex)
        return true
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([String: [TodoItem]].self, from: data) else {
            return
        }
        todosByDate = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(todosByDate) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }

    private func loadWeekly() {
        guard let data = try? Data(contentsOf: weeklyStorageURL),
              let decoded = try? JSONDecoder().decode([String: [TodoItem]].self, from: data) else {
            return
        }
        todosByWeek = decoded
    }

    private func saveWeekly() {
        guard let data = try? JSONEncoder().encode(todosByWeek) else { return }
        try? data.write(to: weeklyStorageURL, options: .atomic)
    }
}
