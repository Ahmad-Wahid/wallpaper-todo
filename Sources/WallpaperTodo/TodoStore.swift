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

    private var storageURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("WallpaperTodo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("todos.json")
    }

    init() {
        let savedTheme = UserDefaults.standard.string(forKey: "WallpaperTheme") ?? WallpaperTheme.midnight.rawValue
        self.theme = WallpaperTheme(rawValue: savedTheme) ?? .midnight
        load()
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
}
