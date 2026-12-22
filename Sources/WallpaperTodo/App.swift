import AppKit

final class WallpaperWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown {
            NSApp.activate(ignoringOtherApps: true)
            makeKey()
        }
        super.sendEvent(event)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var wallpaperWindow: WallpaperWindow?
    private var statusItem: NSStatusItem?
    private let store = TodoStore()
    private var todoVC: TodoViewController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        NSApp.setActivationPolicy(.accessory)
        setupWallpaperWindow()
        setupMenuBar()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    private var isAlwaysOnTop = false
    private let desktopWindowLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    private let originXKey = "WallpaperWindowOriginX"
    private let originYKey = "WallpaperWindowOriginY"
    private let widthKey = "WallpaperWindowWidth"
    private let heightKey = "WallpaperWindowHeight"

    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.photon.WallpaperTodo.plist")
    }

    private var isLaunchAtLoginEnabled: Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    private func initialFrame(for screen: NSScreen) -> NSRect {
        let savedWidth = UserDefaults.standard.double(forKey: widthKey)
        let savedHeight = UserDefaults.standard.double(forKey: heightKey)
        let width: CGFloat = savedWidth >= 380 ? savedWidth : 540
        let height: CGFloat = savedHeight >= 420 ? savedHeight : 640
        if UserDefaults.standard.object(forKey: originXKey) != nil,
           UserDefaults.standard.object(forKey: originYKey) != nil {
            let x = UserDefaults.standard.double(forKey: originXKey)
            let y = UserDefaults.standard.double(forKey: originYKey)
            return NSRect(x: x, y: y, width: width, height: height)
        }
        let visible = screen.visibleFrame
        let x = visible.midX - width / 2
        let y = visible.midY - height / 2
        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }

    private func setupWallpaperWindow() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let frame = initialFrame(for: screen)
        let window = WallpaperWindow(
            contentRect: frame,
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 380, height: 420)
        window.maxSize = NSSize(width: 1200, height: 1200)

        // Sit just above Finder's desktop icon layer so clicks reach the UI, while staying below all normal app windows
        window.level = desktopWindowLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false

        let vc = TodoViewController(store: store)
        self.todoVC = vc
        window.contentViewController = vc
        window.orderBack(nil)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidMove),
            name: NSWindow.didMoveNotification,
            object: window
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResize),
            name: NSWindow.didResizeNotification,
            object: window
        )

        self.wallpaperWindow = window
    }

    @objc private func windowDidMove() {
        guard let origin = wallpaperWindow?.frame.origin else { return }
        UserDefaults.standard.set(origin.x, forKey: originXKey)
        UserDefaults.standard.set(origin.y, forKey: originYKey)
    }

    @objc private func windowDidResize() {
        guard let size = wallpaperWindow?.frame.size else { return }
        UserDefaults.standard.set(size.width, forKey: widthKey)
        UserDefaults.standard.set(size.height, forKey: heightKey)
    }

    @objc private func screenDidChange() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let window = wallpaperWindow else { return }
        window.setFrame(initialFrame(for: screen), display: true)
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "Wallpaper Todo")
        }

        let menu = NSMenu()

        let todayItem = NSMenuItem(title: "Jump to Today", action: #selector(jumpToToday), keyEquivalent: "t")
        todayItem.target = self
        menu.addItem(todayItem)

        let prevItem = NSMenuItem(title: "Previous Day", action: #selector(previousDay), keyEquivalent: "[")
        prevItem.target = self
        menu.addItem(prevItem)

        let nextItem = NSMenuItem(title: "Next Day", action: #selector(nextDay), keyEquivalent: "]")
        nextItem.target = self
        menu.addItem(nextItem)

        menu.addItem(.separator())

        let themeMenu = NSMenu()
        for theme in WallpaperTheme.allCases {
            let themeItem = NSMenuItem(title: theme.rawValue, action: #selector(selectTheme(_:)), keyEquivalent: "")
            themeItem.target = self
            themeItem.representedObject = theme.rawValue
            themeItem.state = (store.theme == theme) ? .on : .off
            themeMenu.addItem(themeItem)
        }
        let themeMenuItem = NSMenuItem(title: "Wallpaper Theme", action: nil, keyEquivalent: "")
        themeMenuItem.submenu = themeMenu
        menu.addItem(themeMenuItem)

        menu.addItem(.separator())

        let alwaysOnTopItem = NSMenuItem(title: "Always on Top", action: #selector(toggleAlwaysOnTop(_:)), keyEquivalent: "")
        alwaysOnTopItem.state = isAlwaysOnTop ? .on : .off
        menu.addItem(alwaysOnTopItem)

        menu.addItem(NSMenuItem(title: "Set Background Picture...", action: #selector(setBackgroundPicture), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Clear Background Picture", action: #selector(clearBackgroundPicture), keyEquivalent: ""))

        let launchItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: "")
        launchItem.target = self
        launchItem.state = isLaunchAtLoginEnabled ? .on : .off
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit WallpaperTodo", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    @objc private func jumpToToday() {
        store.goToToday()
        todoVC?.refreshUI()
    }

    @objc private func previousDay() {
        store.goToPreviousDay()
        todoVC?.refreshUI()
    }

    @objc private func nextDay() {
        store.goToNextDay()
        todoVC?.refreshUI()
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = WallpaperTheme(rawValue: raw) else { return }
        store.theme = theme
        if let menu = sender.menu {
            for item in menu.items {
                item.state = (item == sender) ? .on : .off
            }
        }
    }

    @objc private func setBackgroundPicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        if panel.runModal() == .OK, let url = panel.url {
            UserDefaults.standard.set(url.path, forKey: "WallpaperBackgroundImagePath")
            (NSApp.windows.first?.contentViewController as? TodoViewController)?.reloadBackgroundImage()
        }
    }

    @objc private func clearBackgroundPicture() {
        UserDefaults.standard.removeObject(forKey: "WallpaperBackgroundImagePath")
        (NSApp.windows.first?.contentViewController as? TodoViewController)?.reloadBackgroundImage()
    }

    @objc private func toggleAlwaysOnTop(_ sender: NSMenuItem) {
        isAlwaysOnTop.toggle()
        sender.state = isAlwaysOnTop ? .on : .off
        let targetWindow = NSApp.windows.first
        targetWindow?.level = isAlwaysOnTop ? .floating : desktopWindowLevel
        if isAlwaysOnTop {
            targetWindow?.orderFrontRegardless()
        }
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        if isLaunchAtLoginEnabled {
            try? FileManager.default.removeItem(at: launchAgentURL)
            sender.state = .off
        } else {
            let dir = launchAgentURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let execPath = Bundle.main.executablePath ?? "/Users/photon/mac-wallpaper-app/WallpaperTodo.app/Contents/MacOS/WallpaperTodo"
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>com.photon.WallpaperTodo</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(execPath)</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
            </dict>
            </plist>
            """
            try? plist.write(to: launchAgentURL, atomically: true, encoding: .utf8)
            sender.state = .on
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
struct WallpaperTodoMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
