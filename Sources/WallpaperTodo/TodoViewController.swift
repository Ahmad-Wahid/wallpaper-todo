import AppKit

private final class BackgroundImageView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class DraggableTodoRowView: NSView {
    let itemId: UUID

    init(itemId: UUID) {
        self.itemId = itemId
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit is NSButton ? hit : nil
    }
}

private final class ReorderableListStackView: NSStackView {
    override var mouseDownCanMoveWindow: Bool { false }
    var onMove: ((UUID, Int) -> Void)?

    private var draggingItemId: UUID?
    private var lastDragY: CGFloat?
    private var dragOffsetY: CGFloat = 0
    private var didDrag: Bool = false
    private var floatingPreview: NSImageView?
    var onClickRow: ((UUID) -> Void)?

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let row = arrangedSubviews.compactMap({ $0 as? DraggableTodoRowView }).first(where: { $0.frame.contains(point) }) {
            draggingItemId = row.itemId
            lastDragY = point.y
            dragOffsetY = point.y - row.frame.origin.y
            didDrag = false

            let preview = makePreview(for: row)
            preview.frame = row.frame
            addSubview(preview)
            floatingPreview = preview
            row.alphaValue = 0.3
        } else {
            super.mouseDown(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let itemId = draggingItemId, let lastY = lastDragY else {
            super.mouseDragged(with: event)
            return
        }
        let currentY = convert(event.locationInWindow, from: nil).y
        if let preview = floatingPreview {
            var frame = preview.frame
            frame.origin.y = currentY - dragOffsetY
            preview.frame = frame
        }

        let deltaY = currentY - lastY
        if abs(deltaY) >= 4 {
            didDrag = true
        }
        let stepThreshold: CGFloat = 24
        if deltaY >= stepThreshold {
            lastDragY = currentY
            onMove?(itemId, -1)
            keepPreviewOnTop(for: itemId)
        } else if deltaY <= -stepThreshold {
            lastDragY = currentY
            onMove?(itemId, 1)
            keepPreviewOnTop(for: itemId)
        }
    }

    override func mouseUp(with event: NSEvent) {
        floatingPreview?.removeFromSuperview()
        floatingPreview = nil
        for view in arrangedSubviews {
            view.alphaValue = 1.0
        }
        if let itemId = draggingItemId, !didDrag {
            onClickRow?(itemId)
        }
        draggingItemId = nil
        lastDragY = nil
        didDrag = false
        super.mouseUp(with: event)
    }

    private func keepPreviewOnTop(for itemId: UUID) {
        for view in arrangedSubviews {
            if let row = view as? DraggableTodoRowView, row.itemId == itemId {
                row.alphaValue = 0.3
            } else {
                view.alphaValue = 1.0
            }
        }
        if let preview = floatingPreview {
            preview.removeFromSuperview()
            addSubview(preview)
        }
    }

    private func makePreview(for row: NSView) -> NSImageView {
        let image = NSImage(size: row.bounds.size)
        if let rep = row.bitmapImageRepForCachingDisplay(in: row.bounds) {
            row.cacheDisplay(in: row.bounds, to: rep)
            image.addRepresentation(rep)
        }
        let imageView = NSImageView(image: image)
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 10
        imageView.layer?.shadowColor = NSColor.black.cgColor
        imageView.layer?.shadowOpacity = 0.45
        imageView.layer?.shadowRadius = 8
        imageView.layer?.shadowOffset = CGSize(width: 0, height: -2)
        return imageView
    }
}

@MainActor
final class TodoViewController: NSViewController, NSTextFieldDelegate {
    private let store: TodoStore

    private let cardView = NSView()
    private let backgroundImageView = BackgroundImageView()
    private let backgroundOverlayView = NSView()
    private let scopeControl = NSSegmentedControl(labels: ["Daily", "Weekly"], trackingMode: .selectOne, target: nil, action: nil)
    private let headerDivider = NSView()
    private let dateLabel = NSTextField(labelWithString: "")
    private let subtitleButton = NSButton(title: "", target: nil, action: nil)
    private let inputField = NSTextField()
    private let addButton = NSButton()
    private let scrollView = NSScrollView()
    private let listStack = ReorderableListStackView()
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
        listStack.onMove = { [weak self] itemId, direction in
            guard let self else { return }
            if self.isWeekly {
                self.store.moveWeeklyTodo(id: itemId, direction: direction)
            } else {
                self.store.moveTodo(id: itemId, direction: direction)
            }
            self.refreshUI()
        }
        listStack.onClickRow = { [weak self] itemId in
            guard let self else { return }
            let todos = self.isWeekly ? self.store.currentWeekTodos : self.store.currentTodos
            guard let item = todos.first(where: { $0.id == itemId }),
                  let firstURL = self.detectedURLs(in: item.title).first?.url else { return }
            NSWorkspace.shared.open(firstURL)
        }
        refreshUI()
    }

    private func setupCard() {
        cardView.translatesAutoresizingMaskIntoConstraints = false
        cardView.wantsLayer = true
        cardView.layer?.backgroundColor = NSColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.88).cgColor
        cardView.layer?.cornerRadius = 24
        cardView.layer?.masksToBounds = true
        cardView.layer?.borderWidth = 1
        cardView.layer?.borderColor = NSColor.white.withAlphaComponent(0.18).cgColor
        view.addSubview(cardView)

        backgroundImageView.wantsLayer = true
        backgroundImageView.layer?.contentsGravity = .resizeAspectFill
        backgroundImageView.layer?.masksToBounds = true
        backgroundImageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        backgroundImageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        backgroundImageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        backgroundImageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        backgroundImageView.translatesAutoresizingMaskIntoConstraints = false
        backgroundImageView.isHidden = true
        cardView.addSubview(backgroundImageView)

        backgroundOverlayView.wantsLayer = true
        backgroundOverlayView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.5).cgColor
        backgroundOverlayView.translatesAutoresizingMaskIntoConstraints = false
        backgroundOverlayView.isHidden = true
        cardView.addSubview(backgroundOverlayView)

        NSLayoutConstraint.activate([
            cardView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cardView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            cardView.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            cardView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20),

            backgroundImageView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            backgroundImageView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            backgroundImageView.topAnchor.constraint(equalTo: cardView.topAnchor),
            backgroundImageView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor),

            backgroundOverlayView.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            backgroundOverlayView.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            backgroundOverlayView.topAnchor.constraint(equalTo: cardView.topAnchor),
            backgroundOverlayView.bottomAnchor.constraint(equalTo: cardView.bottomAnchor)
        ])
        reloadBackgroundImage()
    }

    func reloadBackgroundImage() {
        if let path = UserDefaults.standard.string(forKey: "WallpaperBackgroundImagePath"),
           let image = NSImage(contentsOfFile: path),
           let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            backgroundImageView.layer?.contents = cgImage
            backgroundImageView.isHidden = false
            backgroundOverlayView.isHidden = false
        } else {
            backgroundImageView.layer?.contents = nil
            backgroundImageView.isHidden = true
            backgroundOverlayView.isHidden = true
        }
    }

    private var isWeekly: Bool {
        scopeControl.selectedSegment == 1
    }

    private func setupHeader() {
        scopeControl.selectedSegment = 0
        scopeControl.target = self
        scopeControl.action = #selector(didChangeScope)
        scopeControl.translatesAutoresizingMaskIntoConstraints = false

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

        headerDivider.wantsLayer = true
        headerDivider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.12).cgColor
        headerDivider.translatesAutoresizingMaskIntoConstraints = false

        cardView.addSubview(scopeControl)
        cardView.addSubview(prevButton)
        cardView.addSubview(centerStack)
        cardView.addSubview(nextButton)
        cardView.addSubview(headerDivider)

        NSLayoutConstraint.activate([
            scopeControl.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            scopeControl.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 16),

            prevButton.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 20),
            prevButton.topAnchor.constraint(equalTo: scopeControl.bottomAnchor, constant: 12),
            prevButton.widthAnchor.constraint(equalToConstant: 32),
            prevButton.heightAnchor.constraint(equalToConstant: 32),

            nextButton.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -20),
            nextButton.topAnchor.constraint(equalTo: scopeControl.bottomAnchor, constant: 12),
            nextButton.widthAnchor.constraint(equalToConstant: 32),
            nextButton.heightAnchor.constraint(equalToConstant: 32),

            centerStack.centerXAnchor.constraint(equalTo: cardView.centerXAnchor),
            centerStack.topAnchor.constraint(equalTo: scopeControl.bottomAnchor, constant: 8),
            centerStack.leadingAnchor.constraint(greaterThanOrEqualTo: prevButton.trailingAnchor, constant: 8),
            centerStack.trailingAnchor.constraint(lessThanOrEqualTo: nextButton.leadingAnchor, constant: -8),

            headerDivider.topAnchor.constraint(equalTo: centerStack.bottomAnchor, constant: 16),
            headerDivider.leadingAnchor.constraint(equalTo: cardView.leadingAnchor),
            headerDivider.trailingAnchor.constraint(equalTo: cardView.trailingAnchor),
            headerDivider.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    private func setupInput() {
        inputField.placeholderString = "Add a task for this day... (Shift+Enter for new line)"
        inputField.isBordered = false
        inputField.drawsBackground = true
        inputField.backgroundColor = NSColor.white.withAlphaComponent(0.08)
        inputField.textColor = .white
        inputField.font = NSFont.systemFont(ofSize: 14)
        inputField.focusRingType = .none
        inputField.usesSingleLineMode = false
        inputField.lineBreakMode = .byWordWrapping
        inputField.cell?.wraps = true
        inputField.cell?.isScrollable = false
        inputField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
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
            inputField.topAnchor.constraint(equalTo: headerDivider.bottomAnchor, constant: 14),
            inputField.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 20),
            inputField.heightAnchor.constraint(greaterThanOrEqualToConstant: 36),
            inputField.heightAnchor.constraint(lessThanOrEqualToConstant: 120),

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
        let todos = isWeekly ? store.currentWeekTodos : store.currentTodos
        let completed = isWeekly ? store.weeklyCompletedCount : store.completedCount

        dateLabel.stringValue = isWeekly ? store.formattedSelectedWeek : store.formattedSelectedDate
        inputField.placeholderString = isWeekly
            ? "Add a goal for this week... (Shift+Enter for new line)"
            : "Add a task for this day... (Shift+Enter for new line)"
        emptyLabel.stringValue = isWeekly ? "No goals for this week" : "No tasks for this day"

        let countText = todos.isEmpty
            ? ""
            : "  •  \(completed)/\(todos.count) done"
        let isCurrentPeriod = isWeekly ? store.isThisWeek : store.isToday
        if isCurrentPeriod {
            subtitleButton.title = (isWeekly ? "This Week" : "Today") + countText
            subtitleButton.contentTintColor = NSColor.controlAccentColor
        } else {
            subtitleButton.title = (isWeekly ? "Jump to This Week" : "Jump to Today") + countText
            subtitleButton.contentTintColor = NSColor.white.withAlphaComponent(0.75)
        }

        for arranged in listStack.arrangedSubviews {
            listStack.removeArrangedSubview(arranged)
            arranged.removeFromSuperview()
        }

        emptyLabel.isHidden = !todos.isEmpty

        for (index, item) in todos.enumerated() {
            let row = makeTodoRow(item, canMoveUp: index > 0, canMoveDown: index < todos.count - 1)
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

    private func makeTodoRow(_ item: TodoItem, canMoveUp: Bool, canMoveDown: Bool) -> NSView {
        let row = DraggableTodoRowView(itemId: item.id)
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
        let attributedTitle = NSMutableAttributedString(string: item.title, attributes: attrs)
        for match in detectedURLs(in: item.title) {
            attributedTitle.addAttributes([
                .foregroundColor: item.isCompleted
                    ? NSColor.systemBlue.withAlphaComponent(0.5)
                    : NSColor.systemBlue,
                .underlineStyle: NSUnderlineStyle.single.rawValue
            ], range: match.range)
        }
        titleLabel.attributedStringValue = attributedTitle
        titleLabel.maximumNumberOfLines = 0
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let editBtn = makeRowActionButton(
            symbol: "pencil",
            accessibilityDescription: "Edit",
            enabled: true,
            action: #selector(didTapEdit(_:)),
            id: item.id
        )

        let upBtn = makeRowActionButton(
            symbol: "chevron.up",
            accessibilityDescription: "Move Up",
            enabled: canMoveUp,
            action: #selector(didTapMoveUp(_:)),
            id: item.id
        )

        let downBtn = makeRowActionButton(
            symbol: "chevron.down",
            accessibilityDescription: "Move Down",
            enabled: canMoveDown,
            action: #selector(didTapMoveDown(_:)),
            id: item.id
        )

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
        row.addSubview(editBtn)
        row.addSubview(upBtn)
        row.addSubview(downBtn)
        row.addSubview(deleteBtn)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 40),

            checkBtn.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 10),
            checkBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            checkBtn.widthAnchor.constraint(equalToConstant: 24),
            checkBtn.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: checkBtn.trailingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: editBtn.leadingAnchor, constant: -6),
            titleLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 10),
            titleLabel.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -10),

            editBtn.trailingAnchor.constraint(equalTo: upBtn.leadingAnchor, constant: -2),
            editBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            editBtn.widthAnchor.constraint(equalToConstant: 22),
            editBtn.heightAnchor.constraint(equalToConstant: 22),

            upBtn.trailingAnchor.constraint(equalTo: downBtn.leadingAnchor, constant: -2),
            upBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            upBtn.widthAnchor.constraint(equalToConstant: 22),
            upBtn.heightAnchor.constraint(equalToConstant: 22),

            downBtn.trailingAnchor.constraint(equalTo: deleteBtn.leadingAnchor, constant: -4),
            downBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            downBtn.widthAnchor.constraint(equalToConstant: 22),
            downBtn.heightAnchor.constraint(equalToConstant: 22),

            deleteBtn.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -10),
            deleteBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            deleteBtn.widthAnchor.constraint(equalToConstant: 24),
            deleteBtn.heightAnchor.constraint(equalToConstant: 24)
        ])

        return row
    }

    @objc private func didChangeScope() {
        refreshUI()
    }

    @objc private func didTapPrev() {
        if isWeekly {
            store.goToPreviousWeek()
        } else {
            store.goToPreviousDay()
        }
        refreshUI()
    }

    @objc private func didTapNext() {
        if isWeekly {
            store.goToNextWeek()
        } else {
            store.goToNextDay()
        }
        refreshUI()
    }

    @objc private func didTapToday() {
        store.goToToday()
        refreshUI()
    }

    @objc private func didTapAdd() {
        let title = inputField.stringValue
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if isWeekly {
            store.addWeeklyTodo(title: title)
        } else {
            store.addTodo(title: title)
        }
        inputField.stringValue = ""
        refreshUI()
    }

    @objc private func didTapToggle(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        if isWeekly {
            store.toggleWeeklyTodo(id: id)
        } else {
            store.toggleTodo(id: id)
        }
        refreshUI()
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    private func detectedURLs(in text: String) -> [(range: NSRange, url: URL)] {
        guard let detector = Self.linkDetector else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, options: [], range: range).compactMap { match in
            guard let url = match.url else { return nil }
            return (match.range, url)
        }
    }

    @objc private func didTapEdit(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        let todos = isWeekly ? store.currentWeekTodos : store.currentTodos
        guard let item = todos.first(where: { $0.id == id }) else { return }

        let alert = NSAlert()
        alert.messageText = isWeekly ? "Edit Weekly Goal" : "Edit Task"
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 120))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 120))
        textView.isRichText = false
        textView.font = NSFont.systemFont(ofSize: 14)
        textView.string = item.title
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        scroll.documentView = textView

        alert.accessoryView = scroll
        alert.window.initialFirstResponder = textView

        if alert.runModal() == .alertFirstButtonReturn {
            if isWeekly {
                store.updateWeeklyTodo(id: id, title: textView.string)
            } else {
                store.updateTodo(id: id, title: textView.string)
            }
            refreshUI()
        }
    }

    @objc private func didTapDelete(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        if isWeekly {
            store.deleteWeeklyTodo(id: id)
        } else {
            store.deleteTodo(id: id)
        }
        refreshUI()
    }

    @objc private func didTapMoveUp(_ sender: NSButton) {
        moveTodo(sender, direction: -1)
    }

    @objc private func didTapMoveDown(_ sender: NSButton) {
        moveTodo(sender, direction: 1)
    }

    private func moveTodo(_ sender: NSButton, direction: Int) {
        guard let raw = sender.identifier?.rawValue, let id = UUID(uuidString: raw) else { return }
        if isWeekly {
            store.moveWeeklyTodo(id: id, direction: direction)
        } else {
            store.moveTodo(id: id, direction: direction)
        }
        refreshUI()
    }

    private func makeRowActionButton(
        symbol: String,
        accessibilityDescription: String,
        enabled: Bool,
        action: Selector,
        id: UUID
    ) -> NSButton {
        let btn = NSButton()
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: accessibilityDescription)
        btn.isBordered = false
        btn.isEnabled = enabled
        btn.contentTintColor = enabled
            ? NSColor.white.withAlphaComponent(0.6)
            : NSColor.white.withAlphaComponent(0.18)
        btn.target = self
        btn.action = action
        btn.identifier = NSUserInterfaceItemIdentifier(id.uuidString)
        btn.translatesAutoresizingMaskIntoConstraints = false
        return btn
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                textView.insertNewlineIgnoringFieldEditor(nil)
                return true
            }
            didTapAdd()
            return true
        }
        return false
    }
}
