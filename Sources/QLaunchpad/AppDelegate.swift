import AppKit
import Combine
import QLaunchpadCore
import SwiftUI

final class LaunchpadPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        if let sheet = attachedSheet {
            if event.keyCode == 53 {
                endSheet(sheet, returnCode: .alertSecondButtonReturn)
                return
            }
            super.keyDown(with: event)
            return
        }
        if event.keyCode == 53 {
            if let container = contentView as? LaunchpadContainerView, container.isOrganizing {
                container.hideOrganizer()
                return
            }
            NotificationCenter.default.post(name: .qlaunchpadEscapePressed, object: nil)
            return
        }
        if event.modifierFlags.contains(.command), event.keyCode == 43 {
            NotificationCenter.default.post(name: .qlaunchpadOpenSettings, object: nil)
            return
        }
        super.keyDown(with: event)
    }

    /// Fade the panel without the default AppKit window animation glitches.
    override func animationResizeTime(_ newFrame: NSRect) -> TimeInterval {
        0.22
    }
}

extension Notification.Name {
    static let qlaunchpadOpenSettings = Notification.Name("QLaunchpadOpenSettings")
    static let qlaunchpadAppearanceChanged = Notification.Name("QLaunchpadAppearanceChanged")
    static let qlaunchpadHotKeyRecordingChanged = Notification.Name("QLaunchpadHotKeyRecordingChanged")
    static let qlaunchpadEscapePressed = Notification.Name("QLaunchpadEscapePressed")
    static let qlaunchpadCreateNewFolder = Notification.Name("QLaunchpadCreateNewFolder")
    static let qlaunchpadDisplayModeChanged = Notification.Name("QLaunchpadDisplayModeChanged")
    static let qlaunchpadSelectSettingsTab = Notification.Name("QLaunchpadSelectSettingsTab")
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = AppStore()
    private var launchpadPanel: LaunchpadPanel!
    private var containerView: LaunchpadContainerView!
    private var settingsWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var showMenuItem: NSMenuItem?
    private var mainMenuShowItem: NSMenuItem?
    private var mainMenuFullscreenItem: NSMenuItem?
    private var mainMenuFloatingItem: NSMenuItem?
    private var statusMenu: NSMenu?
    private var localHotKeyMonitor: Any?
    /// Above the Dock and all normal apps like native Launchpad, yet below
    /// Force Quit (⌘⌥Esc), Spotlight, and macOS system alerts so the overlay
    /// can NEVER trap the user's screen.
    private static let overlayWindowLevel = NSWindow.Level(
        rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 2
    )
    private var isAnimating = false
    private var animationWatchdog: DispatchWorkItem?
    private var presentationGeneration: UInt = 0
    private var activeAnimationStyle: LaunchpadAnimationStyle = .fly
    private struct TrackpadPresentation {
        let direction: TrackpadPinchDirection
        var isReady: Bool
        var destination: CGFloat?
    }
    private var trackpadPresentation: TrackpadPresentation?
    private var gesturePresentationSubscription: AnyCancellable?
    private var launchReason: LaunchpadLaunchReason = .user
    private var ignoreReopenUntil: Date?
    /// Ignore Dock reopen until the first homepage icons are on screen.
    private var ignoreLaunchReopen = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        // The login-item Apple Event is only reliable while launch is in flight.
        launchReason = LaunchpadLaunchProbe.currentReason()
        // Tile the Dock *before* didFinishLaunching. Flipping
        // .accessory → .regular later makes Dock snapshot whatever
        // low-res Icon Services has at that instant.
        applyDockIconPreference()
        // Overlap the filesystem scan with panel / Metal setup.
        store.load()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        LaunchpadBackgroundPreferences.migrateLegacyMode()
        installMainMenu()
        buildLaunchpadPanel()
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(layoutDidChangeExternally(_:)),
            name: .qlaunchpadLayoutDidChange,
            object: nil
        )
        store.load()
        installHotKey()
        installHotCorner()
        installTrackpadGesture()
        installStatusItem()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(dismissRequested(_:)),
            name: .qlaunchpadDismiss,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleEscapePressed),
            name: .qlaunchpadEscapePressed,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openSettings),
            name: .qlaunchpadOpenSettings,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appearanceChanged),
            name: .qlaunchpadAppearanceChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(backgroundChanged),
            name: .qlaunchpadBackgroundChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(languageChanged),
            name: .qlaunchpadLanguageChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(gridLayoutChanged),
            name: .qlaunchpadGridLayoutChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(hotKeyRecordingChanged(_:)),
            name: .qlaunchpadHotKeyRecordingChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(hotCornerChanged),
            name: .qlaunchpadHotCornerChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(syncMainMenuDisplayModeState),
            name: .qlaunchpadDisplayModeChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appWindowDidBecomeKey(_:)),
            name: NSWindow.didBecomeKeyNotification,
            object: nil
        )
        // LaunchGlass standalone build — no external Sparkle updater.

        // User-initiated starts (first install and later Finder / Spotlight /
        // `open -a`) present the launchpad. A login-item start stays in the
        // background so it does not interrupt the desktop coming up.
        if launchReason.shouldPresentLaunchpad, launchpadPanel != nil {
            ignoreLaunchReopen = true
            showLaunchpad()
        } else if let container = containerView {
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.store.waitUntilLoaded()
                await container.metal.prepareFirstPageIcons()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        LaunchpadHotKeyCenter.shared.uninstall()
        LaunchpadHotCornerCenter.shared.uninstall()
        LaunchpadGestureCenter.shared.uninstall()
        if let localHotKeyMonitor { NSEvent.removeMonitor(localHotKeyMonitor) }
        DistributedNotificationCenter.default().removeObserver(
            self,
            name: .qlaunchpadLayoutDidChange,
            object: nil
        )
    }

    @objc private func layoutDidChangeExternally(_ note: Notification) {
        let domain = note.object as? String
        guard domain == Bundle.main.bundleIdentifier else { return }
        DispatchQueue.main.async { [weak self] in
            self?.store.reloadPersistedLayout()
        }
    }

    /// A regular Dock application receives this callback when its Dock icon is
    /// clicked. Treat the click as a toggle for the Launchpad panel.
    func applicationShouldHandleReopen(
        _ sender: NSApplication,
        hasVisibleWindows flag: Bool
    ) -> Bool {
        // The same launch can deliver reopen immediately after
        // applicationDidFinishLaunching. Ignore that echo so a user start
        // that already presented the launchpad is not toggled closed.
        if ignoreLaunchReopen { return true }
        if let ignoreReopenUntil, Date() < ignoreReopenUntil {
            return true
        }
        toggleLaunchpad()
        return true
    }

    @objc private func screensChanged() {
        guard launchpadPanel.isVisible,
              let screen = launchpadPanel.screen ?? NSScreen.main else { return }
        launchpadPanel.setFrame(screen.frame, display: true)
        containerView.background.prepare(for: screen)
        containerView.updateSearchFieldLayout(on: screen)
    }

    private func buildLaunchpadPanel() {
        guard let screen = NSScreen.main else { return }
        let panel = LaunchpadPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = Self.overlayWindowLevel
        // Keep the current Space when the overlay takes keyboard focus.
        panel.collectionBehavior = [.moveToActiveSpace, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle]
        if #available(macOS 27.0, *) {
            panel.collectionBehavior.insert(.stationary)
        }
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.alphaValue = 0
        panel.animationBehavior = .utilityWindow
        panel.delegate = self

        let container = LaunchpadContainerView(store: store)
        panel.contentView = container
        containerView = container
        launchpadPanel = panel
    }

    func windowDidResignKey(_ notification: Notification) {
        guard notification.object as? NSWindow === launchpadPanel else { return }

        // Opening Settings also makes the Launchpad resign key. Wait until
        // AppKit has finished ordering the new window or attached sheet before
        // deciding whether the Launchpad should be dismissed.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let keyWindow = NSApp.keyWindow
            let isLaunchpadSheet = self.launchpadPanel.attachedSheet != nil
                || keyWindow?.sheetParent === self.launchpadPanel
            guard self.launchpadPanel.isVisible,
                  !self.launchpadPanel.isKeyWindow,
                  self.store.presentation != .hidden,
                  self.settingsWindow?.isKeyWindow != true,
                  self.trackpadPresentation == nil,
                  !isLaunchpadSheet else { return }
            self.dismissLaunchpad()
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        window.contentView = nil
        settingsWindow = nil
        syncSettingsWindowLevel()
        if launchpadPanel?.isVisible == true, store.presentation != .hidden {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard self.launchpadPanel?.isVisible == true, self.store.presentation != .hidden else { return }
                self.launchpadPanel?.makeKey()
            }
        }
    }

    /// Settings already took key from the overlay, so `windowDidResignKey`
    /// will not fire again when the user opens a browser, Sparkle, or
    /// System Settings. Hide the fullscreen overlay so those windows are
    /// not covered.
    func applicationDidResignActive(_ notification: Notification) {
        guard settingsWindow?.isVisible == true else { return }
        dismissLaunchpad()
    }

    /// Sparkle and other in-app windows stay at the normal level. If one
    /// becomes key while the overlay is up, hide the overlay so it is visible.
    @objc private func appWindowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              window !== launchpadPanel,
              window !== settingsWindow,
              window.sheetParent !== launchpadPanel,
              window.sheetParent !== settingsWindow,
              window.level <= .normal else { return }
        dismissLaunchpad()
    }

    private func installHotKey() {
        let center = LaunchpadHotKeyCenter.shared
        center.onPressed = { [weak self] in
            self?.toggleLaunchpad()
        }
        center.install()
        installLaunchpadKeyMonitor()
    }

    private func installHotCorner() {
        let center = LaunchpadHotCornerCenter.shared
        center.onTrigger = { [weak self] screen, corner in
            guard let self else { return }
            let isVisible = self.store.isPresented || self.launchpadPanel?.isVisible == true
            if isVisible {
                if HotCornerPreferences.toggleEnabled {
                    self.dismissLaunchpad()
                }
            } else {
                self.showLaunchpad(on: screen, from: corner)
            }
        }
        center.install()
    }

    private func installTrackpadGesture() {
        let center = LaunchpadGestureCenter.shared
        center.visibleLaunchpad = { [weak self] in
            guard let self, self.launchpadPanel?.isVisible == true,
                  self.store.presentation == .visible, !self.isAnimating,
                  self.settingsWindow?.isKeyWindow != true,
                  self.launchpadPanel.attachedSheet == nil,
                  let screen = self.launchpadPanel.screen ?? NSScreen.main else { return nil }
            return (self.presentationGeneration, screen)
        }
        center.launchpadGeneration = { [weak self] in self?.presentationGeneration }
        center.onProgress = { [weak self] direction, progress, screen in
            self?.updateTrackpadPresentation(direction: direction, progress: progress, on: screen) ?? false
        }
        center.onRelease = { [weak self] direction, completed in
            guard let self, self.trackpadPresentation?.direction == direction else { return }
            let shouldShow = direction == .inward ? completed : !completed
            self.finishTrackpadPresentation(at: shouldShow ? 1 : 0)
        }
        center.onCanvasPinch = { [weak self] event in
            guard let self else { return }
            if event == .ended {
                self.containerView?.metal.handleCanvasTrackpadPinch(.ended)
            } else if self.store.presentation == .visible, !self.isAnimating,
                      self.launchpadPanel.isVisible, !self.launchpadPanel.ignoresMouseEvents,
                      self.settingsWindow?.isKeyWindow != true, self.launchpadPanel.attachedSheet == nil,
                      !self.containerView.isOrganizing {
                self.containerView.metal.handleCanvasTrackpadPinch(event)
            }
        }
        center.install()
        gesturePresentationSubscription = store.$presentation.removeDuplicates().sink { presentation in
            center.setDockPinchEnabled(presentation == .visible || presentation == .dismissing)
            center.setCanvasPinchEnabled(presentation == .visible && GridLayoutPreset.current.isInfiniteCanvas)
        }
    }

    @objc private func hotCornerChanged() {
        LaunchpadHotCornerCenter.shared.reloadWindows()
    }

    /// In-panel navigation only. The toggle shortcut is a Carbon system hotkey.
    private func installLaunchpadKeyMonitor() {
        localHotKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard self.launchpadPanel.isVisible else { return event }
            // A sheet or Settings window may be key while Launchpad remains
            // visible. Let that window handle Return/arrows normally.
            guard self.launchpadPanel.attachedSheet == nil,
                  self.launchpadPanel.isKeyWindow else { return event }

            // Do not steal arrows/Return while an IME candidate window is active.
            if let editor = self.launchpadPanel.firstResponder as? NSTextView,
               editor.hasMarkedText() {
                return event
            }

            if self.containerView.isOrganizing {
                if event.keyCode == 53 {
                    self.containerView.hideOrganizer()
                    return nil
                }
                return event
            }

            // While renaming a folder inline, let arrows/Return/typing go straight
            // to the text field; Esc first exits rename mode instead of closing the folder.
            if self.store.openedFolderID != nil,
               self.launchpadPanel.firstResponder is NSTextView {
                if event.keyCode == 53 {
                    self.launchpadPanel.makeFirstResponder(self.containerView)
                    return nil
                }
                return event
            }

            // Command-modified shortcuts inside LaunchGlass.
            if modifiers.contains(.command),
               modifiers.intersection([.control, .option]).isEmpty {
                switch event.keyCode {
                case 3: // ⌘F — focus search
                    if self.store.openedFolderID != nil {
                        self.store.exitFolder()
                    }
                    NotificationCenter.default.post(name: .qlaunchpadFocusSearch, object: nil)
                    return nil
                case 45: // ⌘N — create new folder
                    if self.store.allowsUserLayoutEditing,
                       !self.store.isSearching,
                       self.store.openedFolderID == nil {
                        NotificationCenter.default.post(name: .qlaunchpadCreateNewFolder, object: nil)
                        return nil
                    }
                case 15: // ⌘R — rescan applications
                    self.store.load()
                    return nil
                default:
                    // ⌘1…⌘9 jump directly to pages 1…9.
                    let pageKeyCodes: [UInt16: Int] = [
                        18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8
                    ]
                    if let targetPage = pageKeyCodes[event.keyCode],
                       !self.store.isSearching,
                       self.store.openedFolderID == nil,
                       targetPage < self.store.pageCount {
                        self.store.goToPage(targetPage)
                        return nil
                    }
                }
                return event
            }

            if !modifiers.intersection([.command, .control, .option]).isEmpty {
                return event
            }

            // Tab / Shift+Tab page navigation when not searching or renaming a folder.
            if event.keyCode == 48,
               !self.store.isSearching,
               self.store.openedFolderID == nil,
               self.store.pageCount > 1 {
                let delta = modifiers.contains(.shift) ? -1 : 1
                let nextPage = max(0, min(self.store.pageCount - 1, self.store.currentPage + delta))
                if nextPage != self.store.currentPage {
                    self.store.goToPage(nextPage)
                }
                return nil
            }

            // Typing an ASCII letter or number anywhere on the launchpad starts
            // a search. Commit the first character before requesting focus so it
            // cannot be lost while SwiftUI installs the native field editor.
            // A folder replaces the search field with its title — do not steal
            // those keys back into search.
            if self.store.openedFolderID == nil,
               !(self.launchpadPanel.firstResponder is NSTextView),
               let characters = self.searchCharacters(from: event) {
                self.store.updateSearch(self.store.searchText + characters)
                NotificationCenter.default.post(name: .qlaunchpadFocusSearch, object: nil)
                return nil
            }

            switch event.keyCode {
            case 53: // Escape — layered: organizer → folder → search → dismiss
                self.handleEscapePressed()
                return nil
            case 123: // Left
                self.store.moveKeyboardFocus(.left)
                return nil
            case 124: // Right
                self.store.moveKeyboardFocus(.right)
                return nil
            case 125: // Down
                self.store.moveKeyboardFocus(.down)
                return nil
            case 126: // Up
                self.store.moveKeyboardFocus(.up)
                return nil
            case 36, 76: // Return / keypad Enter
                switch self.store.focusedItem {
                case .app(let app):
                    self.openAppFromLaunchpad(app)
                    return nil
                case .folder(let folder):
                    self.store.enterFolder(folder.id)
                    return nil
                case nil:
                    break
                }
            default:
                break
            }
            return event
        }
    }

    private func searchCharacters(from event: NSEvent) -> String? {
        guard let characters = event.characters, !characters.isEmpty else { return nil }
        let isASCIIAlphaNumeric = characters.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57)
                || (scalar.value >= 65 && scalar.value <= 90)
                || (scalar.value >= 97 && scalar.value <= 122)
        }
        return isASCIIAlphaNumeric ? characters : nil
    }

    private func openAppFromLaunchpad(_ app: AppInfo) {
        store.recordAppLaunch(app)
        beginDismissal(openingAppID: app.id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            QLaunchAppLauncher.open(app)
        }
    }

    private func installStatusItem() {
        guard statusItem == nil, showMenuBarIconPreference else { return }

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        if let icon = QLaunchpadAppIcon.menuBarImage {
            item.button?.image = icon
        } else {
            item.button?.image = NSImage(
                systemSymbolName: "square.grid.2x2.fill",
                accessibilityDescription: "LaunchGlass"
            )
        }
        item.button?.image?.isTemplate = true
        item.button?.toolTip = "LaunchGlass"
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        let menu = NSMenu()
        let showItem = NSMenuItem(
            title: L10n.tr("menu.show"),
            action: #selector(toggleLaunchpad),
            keyEquivalent: ""
        )
        showItem.target = self
        showMenuItem = showItem
        menu.addItem(showItem)

        let settingsItem = NSMenuItem(
            title: L10n.tr("menu.settings"),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: L10n.tr("menu.quit"),
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)
        statusMenu = menu
        // Do not assign the menu to NSStatusItem. That would make left-click
        // open the menu as well; the button action separates left and right.
        item.menu = nil
    }

    private func removeStatusItem() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
        statusItem = nil
        showMenuItem = nil
        statusMenu = nil
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true

        if isRightClick {
            statusMenu?.popUp(
                positioning: nil,
                at: NSPoint(x: sender.bounds.midX, y: sender.bounds.minY),
                in: sender
            )
        } else {
            toggleLaunchpad()
        }
    }

    private var showMenuBarIconPreference: Bool {
        UserDefaults.standard.object(forKey: QLaunchpadPreferences.showMenuBarIconKey) as? Bool
            ?? QLaunchpadPreferences.defaultShowMenuBarIcon
    }

    private var showDockIconPreference: Bool {
        UserDefaults.standard.object(forKey: QLaunchpadPreferences.showDockIconKey) as? Bool
            ?? QLaunchpadPreferences.defaultShowDockIcon
    }

    @objc private func appearanceChanged() {
        if showMenuBarIconPreference {
            installStatusItem()
        } else {
            removeStatusItem()
        }
        applyDockIconPreference()
        updateStatusMenu()
    }

    @objc private func backgroundChanged() {
        containerView?.background.reloadForPreferenceChange()
    }

    @objc private func languageChanged() {
        installMainMenu()
        if showMenuBarIconPreference {
            removeStatusItem()
            installStatusItem()
        }
        settingsWindow?.title = L10n.tr("settings.window.title")
        updateStatusMenu()
    }

    private func installMainMenu() {
        let mainMenu = NSMenu(title: "MainMenu")

        // 1. App Menu (LaunchGlass)
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "LaunchGlass")
        let aboutItem = NSMenuItem(
            title: L10n.tr("mainMenu.about"),
            action: #selector(openAboutFromMenu),
            keyEquivalent: ""
        )
        aboutItem.target = self
        appMenu.addItem(aboutItem)
        appMenu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: L10n.tr("menu.settings"),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        let showItem = NSMenuItem(
            title: L10n.tr("menu.show"),
            action: #selector(toggleLaunchpad),
            keyEquivalent: ""
        )
        showItem.target = self
        mainMenuShowItem = showItem
        appMenu.addItem(showItem)
        appMenu.addItem(.separator())

        let servicesItem = NSMenuItem(title: L10n.tr("mainMenu.services"), action: nil, keyEquivalent: "")
        let servicesMenu = NSMenu(title: L10n.tr("mainMenu.services"))
        servicesItem.submenu = servicesMenu
        NSApp.servicesMenu = servicesMenu
        appMenu.addItem(servicesItem)
        appMenu.addItem(.separator())

        let hideItem = NSMenuItem(
            title: L10n.tr("mainMenu.hideApp"),
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        hideItem.keyEquivalentModifierMask = [.command]
        appMenu.addItem(hideItem)

        let hideOthersItem = NSMenuItem(
            title: L10n.tr("mainMenu.hideOthers"),
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthersItem.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthersItem)

        appMenu.addItem(
            withTitle: L10n.tr("mainMenu.showAll"),
            action: #selector(NSApplication.unhideAllApplications(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: L10n.tr("menu.quit"),
            action: #selector(quitApplication),
            keyEquivalent: "q"
        )
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        appMenu.addItem(quitItem)

        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. File Menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: L10n.tr("mainMenu.file"))
        let newFolderItem = NSMenuItem(
            title: L10n.tr("context.newFolder"),
            action: #selector(createNewFolderFromMenu),
            keyEquivalent: "n"
        )
        newFolderItem.keyEquivalentModifierMask = [.command]
        newFolderItem.target = self
        fileMenu.addItem(newFolderItem)

        let rescanItem = NSMenuItem(
            title: L10n.tr("sources.rescan"),
            action: #selector(rescanAppsFromMenu),
            keyEquivalent: "r"
        )
        rescanItem.keyEquivalentModifierMask = [.command]
        rescanItem.target = self
        fileMenu.addItem(rescanItem)
        fileMenu.addItem(.separator())

        let closeWindowItem = NSMenuItem(
            title: L10n.tr("mainMenu.closeWindow"),
            action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w"
        )
        closeWindowItem.keyEquivalentModifierMask = [.command]
        fileMenu.addItem(closeWindowItem)

        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // 3. Edit Menu (enables native Cmd+C/V/X/A/Z in search, folder rename & Settings)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: L10n.tr("mainMenu.edit"))
        editMenu.addItem(withTitle: L10n.tr("mainMenu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: L10n.tr("mainMenu.redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L10n.tr("mainMenu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L10n.tr("mainMenu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L10n.tr("mainMenu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L10n.tr("common.delete"), action: #selector(NSText.delete(_:)), keyEquivalent: "")
        editMenu.addItem(withTitle: L10n.tr("mainMenu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 4. View Menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: L10n.tr("mainMenu.view"))
        let fullscreenItem = NSMenuItem(
            title: L10n.tr("displayMode.fullscreen.title"),
            action: #selector(selectFullscreenModeFromMenu),
            keyEquivalent: ""
        )
        fullscreenItem.target = self
        mainMenuFullscreenItem = fullscreenItem
        viewMenu.addItem(fullscreenItem)

        let floatingItem = NSMenuItem(
            title: L10n.tr("displayMode.floating.title"),
            action: #selector(selectFloatingModeFromMenu),
            keyEquivalent: ""
        )
        floatingItem.target = self
        mainMenuFloatingItem = floatingItem
        viewMenu.addItem(floatingItem)
        viewMenu.addItem(.separator())

        let organizeItem = NSMenuItem(
            title: L10n.tr("organize.menu"),
            action: #selector(openOrganizerFromMenu),
            keyEquivalent: ""
        )
        organizeItem.target = self
        viewMenu.addItem(organizeItem)

        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // 5. Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.tr("mainMenu.window"))
        let minimizeItem = NSMenuItem(
            title: L10n.tr("mainMenu.minimize"),
            action: #selector(NSWindow.performMiniaturize(_:)),
            keyEquivalent: "m"
        )
        minimizeItem.keyEquivalentModifierMask = [.command]
        windowMenu.addItem(minimizeItem)
        windowMenu.addItem(
            withTitle: L10n.tr("mainMenu.zoom"),
            action: #selector(NSWindow.performZoom(_:)),
            keyEquivalent: ""
        )
        windowMenu.addItem(.separator())
        windowMenu.addItem(
            withTitle: L10n.tr("mainMenu.bringAllToFront"),
            action: #selector(NSApplication.arrangeInFront(_:)),
            keyEquivalent: ""
        )
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
        syncMainMenuDisplayModeState()
    }

    @objc private func syncMainMenuDisplayModeState() {
        let mode = LaunchGlassDisplayMode.current
        mainMenuFullscreenItem?.state = (mode == .fullscreen) ? .on : .off
        mainMenuFloatingItem?.state = (mode == .floating) ? .on : .off
    }

    @objc private func openAboutFromMenu() {
        showSettingsWindow()
        NotificationCenter.default.post(name: .qlaunchpadSelectSettingsTab, object: nil, userInfo: ["tab": "about"])
    }

    @objc private func createNewFolderFromMenu() {
        if !store.isPresented {
            showLaunchpad()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NotificationCenter.default.post(name: .qlaunchpadCreateNewFolder, object: nil)
        }
    }

    @objc private func rescanAppsFromMenu() {
        store.load()
    }

    @objc private func selectFullscreenModeFromMenu() {
        LaunchGlassDisplayMode.current = .fullscreen
    }

    @objc private func selectFloatingModeFromMenu() {
        LaunchGlassDisplayMode.current = .floating
    }

    @objc private func openOrganizerFromMenu() {
        if !store.isPresented {
            showLaunchpad()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            NotificationCenter.default.post(name: .qlaunchpadOpenOrganizer, object: nil)
        }
    }

    private func applyDockIconPreference() {
        // Do not assign applicationIconImage here. Packaged builds rely on
        // Assets.car via CFBundleIconName; a raster override is what made
        // the Dock icon intermittently blurry.
        NSApp.setActivationPolicy(showDockIconPreference ? .regular : .accessory)
    }

    @objc private func hotKeyRecordingChanged(_ note: Notification) {
        let recording = note.userInfo?["recording"] as? Bool ?? false
        LaunchpadHotKeyCenter.shared.setSuspended(recording)
    }

    @objc private func gridLayoutChanged() {
        store.applyGridLayoutChange()
        LaunchpadGestureCenter.shared.setCanvasPinchEnabled(
            store.presentation == .visible && GridLayoutPreset.current.isInfiniteCanvas
        )
    }

    @objc private func toggleLaunchpad() {
        if store.isPresented || launchpadPanel.isVisible {
            dismissLaunchpad()
        } else {
            showLaunchpad()
        }
        updateStatusMenu()
    }

    // MARK: - Show / hide with correct fade

    private func updateTrackpadPresentation(
        direction: TrackpadPinchDirection, progress: CGFloat, on screen: NSScreen
    ) -> Bool {
        let phase = direction == .inward ? progress : 1 - progress
        if let transition = trackpadPresentation {
            guard transition.direction == direction, transition.destination == nil else { return false }
            containerView.setTrackpadPresentationProgress(phase, direction: direction)
            return true
        }

        guard !isAnimating, let panel = launchpadPanel, panel.attachedSheet == nil else { return false }
        switch direction {
        case .inward:
            guard store.presentation == .hidden, !panel.isVisible else { return false }
            isAnimating = true
            presentationGeneration &+= 1
            let generation = presentationGeneration
            activeAnimationStyle = LaunchpadAnimationStyle.resolved()
            trackpadPresentation = TrackpadPresentation(direction: direction, isReady: false)
            panel.ignoresMouseEvents = true
            store.beginPresenting()
            containerView.metal.beginPresentationHold()
            panel.setFrame(screen.frame, display: false)
            panel.animationBehavior = .none
            containerView.prepareForShow(on: screen, animationStyle: .fly)
            containerView.setTrackpadPresentationProgress(phase, direction: direction)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            LaunchpadHotCornerCenter.shared.bringToFront()
            containerView.metal.submitFirstPresentationFrame(style: .fly) { [weak self] in
                guard let self, self.presentationGeneration == generation,
                      let transition = self.trackpadPresentation, transition.direction == .inward,
                      transition.destination != 0 else { return }
                self.trackpadPresentation?.isReady = true
                self.containerView.revealPrimedTrackpadContent()
                if let destination = transition.destination {
                    self.settleTrackpadPresentation(at: destination)
                }
            }
        case .outward:
            guard store.presentation == .visible, panel.isVisible else { return false }
            isAnimating = true
            trackpadPresentation = TrackpadPresentation(direction: direction, isReady: true)
            panel.ignoresMouseEvents = true
            containerView.setTrackpadPresentationProgress(phase, direction: direction)
        }
        return true
    }

    private func finishTrackpadPresentation(at destination: CGFloat) {
        guard let transition = trackpadPresentation, transition.destination == nil else { return }
        trackpadPresentation?.destination = destination
        if destination == 0 {
            store.beginDismissing()
        }
        if transition.isReady || destination == 0 {
            settleTrackpadPresentation(at: destination)
        }
    }

    private func settleTrackpadPresentation(at destination: CGFloat) {
        let generation = presentationGeneration
        let isOpening = trackpadPresentation?.direction == .inward
        let initialPosition: CGFloat = isOpening ? 0 : 1
        let distance = abs(destination - containerView.displayedTrackpadProgress)
        let duration: TimeInterval
        if distance < 0.0001 {
            duration = 0.01
        } else if destination == initialPosition {
            duration = 0.24 + 0.36 * distance
        } else if isOpening {
            duration = 0.16 + 0.45 * distance
        } else {
            duration = 0.18 + 0.2 * distance
        }
        containerView.settleTrackpadPresentation(at: destination, duration: duration) { [weak self] in
            guard let self, self.presentationGeneration == generation,
                  self.trackpadPresentation != nil else { return }
            self.trackpadPresentation = nil
            self.launchpadPanel.ignoresMouseEvents = false
            self.ignoreLaunchReopen = false
            if destination == 0 {
                self.containerView.metal.hideTrackpadPresentation()
                self.completeDismissal(generation: generation)
            } else {
                self.containerView.endTrackpadPresentation()
                self.store.markVisible()
                self.launchpadPanel.makeKey()
                self.syncSettingsWindowLevel()
                self.ignoreReopenUntil = Date().addingTimeInterval(0.8)
                self.isAnimating = false
                if isOpening {
                    NotificationCenter.default.post(name: .qlaunchpadFocusSearch, object: nil)
                    self.store.reloadCatalogIfChanged()
                }
                self.updateStatusMenu()
            }
        }
    }

    private func preferredScreen(explicit: NSScreen?) -> NSScreen? {
        if let explicit { return explicit }
        if QLaunchpadPreferences.followCursorScreen {
            let mouse = NSEvent.mouseLocation
            if let cursorScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
                return cursorScreen
            }
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func armAnimationWatchdog(generation: UInt, dismissIfStuck: Bool) {
        animationWatchdog?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.presentationGeneration == generation else { return }
            self.isAnimating = false
            self.launchpadPanel?.ignoresMouseEvents = false
            if dismissIfStuck, self.store.presentation == .dismissing {
                self.completeDismissal(generation: generation)
            } else if !dismissIfStuck, self.store.presentation == .presenting {
                self.beginContentPresentation(
                    generation: generation,
                    animationStyle: self.activeAnimationStyle
                )
            }
        }
        animationWatchdog = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4, execute: work)
    }

    private func showLaunchpad(
        on triggerScreen: NSScreen? = nil,
        from corner: LaunchpadPresentationCorner? = nil
    ) {
        guard !isAnimating else { return }
        guard let screen = preferredScreen(explicit: triggerScreen) else { return }

        isAnimating = true
        presentationGeneration &+= 1
        let generation = presentationGeneration
        let animationStyle = LaunchpadAnimationStyle.resolved(forHotCorner: corner != nil)
        activeAnimationStyle = animationStyle
        armAnimationWatchdog(generation: generation, dismissIfStuck: false)

        store.beginPresenting()
        containerView.metal.beginPresentationHold()

        launchpadPanel.setFrame(screen.frame, display: false)
        launchpadPanel.animationBehavior = .none
        launchpadPanel.ignoresMouseEvents = false
        containerView.prepareForShow(on: screen, animationStyle: animationStyle)

        launchpadPanel.alphaValue = 1
        launchpadPanel.orderFrontRegardless()
        // Keep hot-corner tracking sensors above the LaunchGlass overlay so
        // touching the same corner again cleanly dismisses LaunchGlass.
        LaunchpadHotCornerCenter.shared.bringToFront()
        if animationStyle == .none {
            containerView.showWallpaperImmediately()
        }
        // Borrow keyboard focus without moving the active app out of its Space.
        launchpadPanel.makeKey()
        syncSettingsWindowLevel()

        containerView.metal.submitFirstPresentationFrame(style: animationStyle, from: corner) { [weak self] in
            self?.beginContentPresentation(
                generation: generation,
                animationStyle: animationStyle
            )
        }
    }

    private func beginContentPresentation(
        generation: UInt,
        animationStyle: LaunchpadAnimationStyle
    ) {
        guard generation == presentationGeneration,
              store.presentation == .presenting,
              launchpadPanel.isVisible else { return }

        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .qlaunchpadFocusSearch, object: nil)
        }

        if animationStyle != .none {
            containerView.animateWallpaperIn(duration: animationStyle.duration * 0.9)
        }

        // The GPU has replaced any retained drawable with this presentation's
        // transparent start frame, so revealing Metal cannot flash old icons.
        containerView.revealPrimedMetalContent()

        NotificationCenter.default.post(
            name: .qlaunchpadPresentationChanged,
            object: nil,
            userInfo: [
                "showing": true,
                "animationStyle": animationStyle.rawValue
            ]
        )
        // Check the catalog after the open animation. The first-page bake
        // already waited for the initial scan so this pass does not block UI.
        DispatchQueue.main.asyncAfter(deadline: .now() + animationStyle.duration) { [weak self] in
            guard let self,
                  generation == self.presentationGeneration,
                  self.store.isPresented,
                  self.launchpadPanel.isVisible else { return }
            self.store.reloadCatalogIfChanged()
        }
        animationWatchdog?.cancel()
        ignoreLaunchReopen = false
        ignoreReopenUntil = Date().addingTimeInterval(0.8)
        isAnimating = false
        updateStatusMenu()
    }

    @objc private func handleEscapePressed() {
        if containerView.isOrganizing {
            containerView.hideOrganizer()
            return
        }
        if store.openedFolderID != nil {
            if launchpadPanel.firstResponder is NSTextView {
                launchpadPanel.makeFirstResponder(containerView)
                return
            }
            store.exitFolder()
            return
        }
        if !store.searchText.isEmpty {
            store.updateSearch("")
            return
        }
        dismissLaunchpad()
    }

    @objc private func dismissLaunchpad() {
        beginDismissal(openingAppID: nil)
    }

    @objc private func dismissRequested(_ note: Notification) {
        beginDismissal(openingAppID: note.userInfo?["openingAppID"] as? String)
    }

    private func beginDismissal(openingAppID: String?) {
        if trackpadPresentation != nil {
            finishTrackpadPresentation(at: 0)
            return
        }
        if containerView.isOrganizing && openingAppID == nil {
            containerView.hideOrganizer()
            return
        }
        // Ignore when already dismissed or mid-dismiss.
        if store.presentation == .dismissing || store.presentation == .hidden {
            return
        }
        guard launchpadPanel.isVisible || store.presentation == .presenting else {
            return
        }

        ignoreLaunchReopen = false
        isAnimating = true
        presentationGeneration &+= 1
        let generation = presentationGeneration
        let animationStyle = activeAnimationStyle
        armAnimationWatchdog(generation: generation, dismissIfStuck: true)
        let dismissalDuration = animationStyle.dismissalDuration
            * CFTimeInterval(store.presentationProgress)
        store.beginDismissing()
        syncSettingsWindowLevel()

        var presentationInfo: [String: Any] = [
            "showing": false,
            "animationStyle": animationStyle.rawValue
        ]
        if let openingAppID {
            presentationInfo["openingAppID"] = openingAppID
        }
        NotificationCenter.default.post(
            name: .qlaunchpadPresentationChanged,
            object: nil,
            userInfo: presentationInfo
        )

        if dismissalDuration <= 0.0001 {
            completeDismissal(generation: generation)
        } else if animationStyle == .fade {
            // Fade the composited panel as one surface so wallpaper, Metal
            // icons, labels and SwiftUI chrome disappear in exact sync.
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = dismissalDuration
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                context.allowsImplicitAnimation = true
                launchpadPanel.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                Task { @MainActor in
                    self?.completeDismissal(generation: generation)
                }
            })
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + dismissalDuration + 0.02) {
                self.completeDismissal(generation: generation)
            }
        }
    }

    private func completeDismissal(generation: UInt) {
        guard generation == presentationGeneration else { return }
        animationWatchdog?.cancel()
        containerView.hideImmediately()
        launchpadPanel.animationBehavior = .none
        launchpadPanel.ignoresMouseEvents = false
        launchpadPanel.alphaValue = 0
        launchpadPanel.orderOut(nil)
        LaunchpadGestureCenter.shared.setDockPinchEnabled(false)
        containerView.background.refreshAfterHide()
        store.markHidden()
        isAnimating = false
        syncSettingsWindowLevel()
        updateStatusMenu()
    }

    @objc private func quitApplication() {
        NSApp.terminate(nil)
    }

    private func updateStatusMenu() {
        let visible = launchpadPanel?.isVisible == true && store.presentation != .hidden
        let title = L10n.tr(visible ? "menu.hide" : "menu.show")
        showMenuItem?.title = title
        mainMenuShowItem?.title = title
    }

    @objc private func openSettings() {
        showSettingsWindow()
    }

    private func showSettingsWindow() {
        if let settingsWindow {
            syncSettingsWindowLevel()
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 580),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.tr("settings.window.title")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 620, height: 520)
        // Keep Settings above the LaunchGlass overlay when opened from it.
        // Drop back to `.normal` once the overlay is gone.
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: SettingsView(store: store))
        window.center()
        settingsWindow = window
        syncSettingsWindowLevel()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func syncSettingsWindowLevel() {
        guard let settingsWindow else { return }
        settingsWindow.level = store.isPresented
            ? NSWindow.Level(rawValue: Self.overlayWindowLevel.rawValue + 1)
            : .normal
    }
}
