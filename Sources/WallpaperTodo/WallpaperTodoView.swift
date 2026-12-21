import SwiftUI

struct WallpaperTodoView: View {
    @Bindable var store: TodoStore
    @State private var newTodoTitle: String = ""
    @State private var hoveredTodoId: UUID?

    var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()
                .overlay(Color.white.opacity(0.12))
            inputView
            todoListView
        }
        .frame(width: 500, height: 600)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.85))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 20, x: 0, y: 10)
        .padding(20)
        .preferredColorScheme(.dark)
    }

    private var headerView: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        store.goToPreviousDay()
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Previous Day")

                Spacer()

                VStack(spacing: 4) {
                    Text(store.formattedSelectedDate)
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)

                    HStack(spacing: 8) {
                        if store.isToday {
                            Text("Today")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.3), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        } else {
                            Button("Jump to Today") {
                                withAnimation(.snappy(duration: 0.2)) {
                                    store.goToToday()
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.12), in: Capsule())
                            .foregroundStyle(.white.opacity(0.85))
                        }

                        if !store.currentTodos.isEmpty {
                            Text("• \(store.completedCount)/\(store.currentTodos.count) done")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }

                Spacer()

                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        store.goToNextDay()
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.1), in: Circle())
                }
                .buttonStyle(.plain)
                .help("Next Day")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
    }

    private var inputView: some View {
        HStack(spacing: 10) {
            TextField("Add a task for this day...", text: $newTodoTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onSubmit {
                    submitNewTodo()
                }

            Button {
                submitNewTodo()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(
                        newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? Color.white.opacity(0.08)
                        : Color.accentColor,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(newTodoTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private var todoListView: some View {
        if store.currentTodos.isEmpty {
            VStack(spacing: 10) {
                Spacer()
                Image(systemName: "checklist")
                    .font(.system(size: 36))
                    .foregroundStyle(.white.opacity(0.25))
                Text("No tasks for this day")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(store.currentTodos) { item in
                        todoRow(item)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }

    private func todoRow(_ item: TodoItem) -> some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.snappy(duration: 0.15)) {
                    store.toggleTodo(id: item.id)
                }
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(item.isCompleted ? Color.accentColor : .white.opacity(0.45))
            }
            .buttonStyle(.plain)

            Text(item.title)
                .font(.system(size: 15))
                .strikethrough(item.isCompleted, color: .white.opacity(0.4))
                .foregroundStyle(item.isCompleted ? .white.opacity(0.4) : .white.opacity(0.92))
                .frame(maxWidth: .infinity, alignment: .leading)

            if hoveredTodoId == item.id {
                Button {
                    withAnimation(.snappy(duration: 0.15)) {
                        store.deleteTodo(id: item.id)
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundStyle(.red.opacity(0.8))
                        .padding(6)
                        .background(Color.red.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hoveredTodoId == item.id ? Color.white.opacity(0.08) : Color.white.opacity(0.03))
        )
        .onHover { isHovering in
            hoveredTodoId = isHovering ? item.id : nil
        }
    }

    private func submitNewTodo() {
        let title = newTodoTitle
        newTodoTitle = ""
        withAnimation(.snappy(duration: 0.2)) {
            store.addTodo(title: title)
        }
    }
}
