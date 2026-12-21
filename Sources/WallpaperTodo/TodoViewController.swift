import AppKit

@MainActor
final class TodoViewController: NSViewController, NSTextFieldDelegate {
    private let store: TodoStore

    private let cardView = NSView()
    private let dateLabel = NSTextField(labelWithString: "")
    private let subtitleButton = NSButton(title: "", target: nil, action: nil)
    private let inputField = NSTextField()
    private let addButton = NSButton()
    private let scrollView = NSScrollView()
    private let listStack = NSStackView()
    private let emptyLabel = NSTextField(labelWithString: "No tasks for this day")

    init(store: TodoStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 540, height: 640))
        root.wantsLayer = true
        self.view = root

        setupCard()
        setupHeader()
        setupInput()
        setupList()
        refreshUI()
    }

    private func setupCard() {
        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.wantsLayer = true
        cardView.layer?.backgroundColor = NSColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.88).cgColor
        cardView.layer?.cornerRadius = 24
        cardView.layer?.borderWidth = 1
        cardView.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        view.addSubview(cardView)

        NSLayoutConstraint.activate([
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            cardView.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            cardView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20)
        ])
    }

    private func setupHeader() {
        let prevButton = makeNavButton(symbol: "chevron.left", action: #selector(didTapPrev))
        let nextButton = makeNavButton(symbol: "chevron.right", action: #selector(didTapNext))

        dateLabel.font = NSFont.systemFont(ofSize: 20, weight: .semibold)
        dateLabel.textColor = .white
        dateLabel.alignment = .center
        dateLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleButton.isBordered = false
        subtitleButton.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        subtitleButton.target = self
        subtitleButton.action = #selector(didTapToday)
        subtitleButton.translatesAutoresizingMaskIntoConstraints = false

        let centerStack = NSStackView(views: [dateLabel, subtitleButton])
        centerStack.orientation = .vertical
        centerStack.alignment = .centerX
        centerStack.spacing = 4
        centerStack.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false

        cardView.addSubview(prevButton)
        cardView.addSubview(centerStack)
        cardView.addSubview(nextButton)
        cardView.addSubview(divider)

        NSLayoutConstraint.activate([
            prevButton.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 20),
            prevButton.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 22),
            prevButton.widthAnchor.constraint(equalToConstant: 32),
            prevButton.heightAnchor.constraint(equalToConstant: 32),

            nextButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -20),
            nextButton.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 22),
            nextButton.widthAnchor.constraint(equalToConstant: 32),
            nextButton.heightAnchor.constraint(equalToConstant: 32),

            centerStack.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            centerStack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 18),
            centerStack.leadingAnchor.constraint(greaterThanOrEqualTo: prevButton.trailingAnchor, constant: 8),
            centerStack.trailingAnchor.constraint(lessThanOrEqualTo: nextButton.leadingAnchor, constant: -8),

            divider.topAnchor.constraint(equalTo: centerStack.bottomAnchor, constant: 16),
            divider.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            divider.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            divider.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    private func setupInput() {
        inputField.placeholderString = "Add a task for this day..."
        inputField.isBordered = false
        inputField.drawsBackground = true
        inputField.backgroundColor = NSColor.white.withAlphaComponent(0.08)
        inputField.textColor = .white
        inputField.font = NSFont.systemFont(ofSize: 14)
        inputField.focusRingType = .none
        inputField.wantsLayer = true
        inputField.layer?.cornerRadius = 10
        inputField.delegate = self
        inputField.translatesAutoresizingMaskIntoConstraints = false

        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Add")
        addButton.isBordered = false
        addButton.wantsLayer = true
        addButton.layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        addButton.layer?.cornerRadius = 10
        addButton.contentTintColor = .white
        addButton.target = self
        addButton.action = #selector(didTapAdd)
        addButton.translatesAutoresizingMaskIntoConstraints = false

        cardView.addSubview(inputField)
        cardView.addSubview(addButton)

        NSLayoutConstraint.activate([
            inputField.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 92),
            inputField.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 20),
            inputField.heightAnchor.constraint(equalToConstant: 36),

            addButton.leadingAnchor.constraint(equalTo: inputField.trailingAnchor, constant: 10),
            addButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -20),
            addButton.centerYAnchor.constraint(equalTo: inputField.centerYAnchor),
            addButton.widthAnchor.constraint(equalToConstant: 36),
            addButton.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    private func setupList() {
        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 6
        listStack.translatesAutoresizingMaskIntoConstraints = false

        let clipView = NSClipView()
        clipView.drawsBackground = false
        clipView.documentView = listStack

        scrollView.contentView = clipView
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        emptyLabel.textColor = NSColor.white.withAlphaComponent(0.45)
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        cardView.addSubview(scrollView)
        cardView.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: inputField.bottomAnchor, constant: 14),
            scrollView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 16),
            scrollView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),
            scrollView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -16),

            listStack.topAnchor.constraint(equalTo: clipView.topAnchor),
            listStack.leadingAnchor.constraint(equalTo: clipView.leadingAnchor),
            listStack.trailingAnchor.constraint(equalTo: clipView.trailingAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor)
        ])
    }

    func refreshUI() {
        dateLabel.stringValue = store.formattedSelectedDate

        let countText = store.currentTodos.isEmpty
            ? ""
            : "  •  \(store.completedCount)/\(store.currentTodos.count) done"
        if store.isToday {
            subtitleButton.title = "Today\(countText)"
            subtitleButton.contentTintColor = NSColor.controlAccentColor
        } else {
            subtitleButton.title = "Jump to Today\(countText)"
            subtitleButton.contentTintColor = NSColor.white.withAlphaComponent(0.75)
        }

        for arranged in listStack.arrangedSubviews {
            listStack.removeArrangedSubview(arranged)
            arranged.removeFromSuperview()
        }

        let todos = store.currentTodos
        emptyLabel.isHidden = !todos.isEmpty

        for item in todos {
            let row = makeTodoRow(item)
            listStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
    }

    private func makeNavButton(symbol: String, action: Selector) -> NSButton {
        let btn = NSButton()
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        btn.isBordered = false
        btn.wantsLayer = true
        btn.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.1).cgColor
        btn.layer?.cornerRadius = 16
        btn.contentTintColor = .white
        btn.target = self
        btn.action = action
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }

    private func makeTodoRow(_ item: TodoItem) -> NSView {
        let row = NSView()
        row.wantsLayer = true
        row.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.05).cgColor
        row.layer?.cornerRadius = 10
        row.translatesAutoresizingMaskIntoConstraints = false

        let checkBtn = NSButton()
        checkBtn.image = NSImage(
            systemSymbolName: item.isCompleted ? "checkmark.circle.fill" : "circle",
            accessibilityDescription: "Toggle"
        )
        checkBtn.isBordered = false
        checkBtn.contentTintColor = item.isCompleted
            ? NSColor.controlAccentColor
            : NSColor.white.withAlphaComponent(0.5)
        checkBtn.target = self
        checkBtn.action = #selector(didTapToggle(_:))
        checkBtn.identifier = NSUserInterfaceItemIdentifier(item.id.uuidString)
        checkBtn.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = NSTextField(labelWithString: "")
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14),
            .foregroundColor: item.isCompleted
                ? NSColor.white.withAlphaComponent(0.4)
                : NSColor.white.withAlphaComponent(0.92),
            .strikethroughStyle: item.isCompleted ? NSUnderlineStyle.single.rawValue : 0
        ]
        titleLabel.attributedStringValue = NSAttributedString(string: item.title, attributes: attrs)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let deleteBtn = NSButton()
        deleteBtn.image = NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete")
        deleteBtn.isBordered = false
        deleteBtn.contentTintColor = NSColor.systemRed.withAlphaComponent(0.8)
        deleteBtn.target = self
        deleteBtn.action = #selector(didTapDelete(_:))
        deleteBtn.identifier = NSUserInterfaceItemIdentifier(item.id.uuidString)
        deleteBtn.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(checkBtn)
        row.addSubview(titleLabel)
        row.addSubview(deleteBtn)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 40),

            checkBtn.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
            checkBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            checkBtn.widthAnchor.constraint(equalToConstant: 24),
            checkBtn.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: checkBtn.trailingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: deleteBtn.leadingAnchor, constant: -8),
            titleLabel.centerYAnchor.constraint(equalTo: row.centerYAnchor),

            deleteBtn.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -10),
            deleteBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            deleteBtn.widthAnchor.constraint(equalToConstant: 24),
            deleteBtn.heightAnchor.constraint(equalToConstant: 24)
        ])

        return row
    }

    @objc private func didTapPrev() {
        store.goToPreviousDay()
        refreshUI()
    }

    @objc private func didTapNext() {
        store.goToNextDay()
        refreshUI()
    }

    @objc private func didTapToday() {
        store.goToToday()
        refreshUI()
    }

    @objc private func didTapAdd() {
        let title = inputField.stringValue
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.addTodo(title: title)
        inputField.stringValue = ""
        refreshUI()
    }

    @objc private func didTapToggle(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        store.toggleTodo(id: id)
        refreshUI()
    }

    @objc private func didTapDelete(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        store.deleteTodo(id: id)
        refreshUI()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            didTapAdd()
            return true
        }
        return false
    }
}
