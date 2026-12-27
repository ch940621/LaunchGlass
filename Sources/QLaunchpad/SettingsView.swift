import AppKit
import QLaunchpadCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Navigation Tabs

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case appearance
    case applications
    case ai
    case about

    var id: Self { self }

    var title: String { L10n.tr("settings.tab.\(rawValue)") }

    var subtitle: String { L10n.tr("settings.tab.\(rawValue).subtitle") }

    var symbol: String {
        switch self {
        case .general: "bolt.fill"
        case .appearance: "sparkles"
        case .applications: "square.grid.2x2.fill"
        case .ai: "wand.and.stars"
        case .about: "info"
        }
    }

    var badgeColors: [Color] {
        switch self {
        case .general: [Color(red: 0.16, green: 0.56, blue: 0.99), Color(red: 0.08, green: 0.38, blue: 0.88)]
        case .appearance: [Color(red: 0.56, green: 0.32, blue: 0.96), Color(red: 0.38, green: 0.22, blue: 0.86)]
        case .applications: [Color(red: 0.98, green: 0.52, blue: 0.14), Color(red: 0.90, green: 0.34, blue: 0.10)]
        case .ai: [Color(red: 0.92, green: 0.26, blue: 0.62), Color(red: 0.62, green: 0.24, blue: 0.92)]
        case .about: [Color(red: 0.12, green: 0.72, blue: 0.78), Color(red: 0.10, green: 0.52, blue: 0.76)]
        }
    }
}

// MARK: - Root Settings Window

struct SettingsView: View {
    @ObservedObject var store: AppStore
    @ObservedObject private var language = LocalizationManager.shared
    @State private var selection: SettingsTab = .general

    private var appIcon: NSImage {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" {
            let systemIcon = NSWorkspace.shared.icon(forFile: bundleURL.path)
            if systemIcon.size.width > 0 { return systemIcon }
        }
        return QLaunchpadAppIcon.image ?? NSApplication.shared.applicationIconImage
    }

    private var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    var body: some View {
        HStack(spacing: 0) {
            // Frosted macOS Sidebar
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("LaunchGlass")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        Text("v\(shortVersion)")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.top, 38)
                .padding(.bottom, 16)

                VStack(spacing: 3) {
                    ForEach(SettingsTab.allCases) { tab in
                        SidebarTabButton(
                            tab: tab,
                            isSelected: selection == tab
                        ) {
                            withAnimation(.easeOut(duration: 0.14)) {
                                selection = tab
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)

                Spacer(minLength: 0)

                // Quick live status footer
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.green.opacity(0.85))
                        .frame(width: 6, height: 6)
                    Text("Metal Display P3")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .frame(width: 196)
            .background(SettingsSidebarBackground())

            Divider()

            // Main Content Canvas
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    SettingsIconBadge(symbol: selection.symbol, colors: selection.badgeColors, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(selection.title)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                        Text(selection.subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 12)

                Divider()

                Group {
                    switch selection {
                    case .general:
                        GeneralSettingsView(store: store)
                    case .appearance:
                        AppearanceSettingsView(store: store)
                    case .applications:
                        ApplicationSettingsView(store: store)
                    case .ai:
                        AISettingsView()
                    case .about:
                        AboutSettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 620, minHeight: 520)
        .ignoresSafeArea(.container, edges: .top)
        .environment(\.locale, language.locale)
        .onReceive(NotificationCenter.default.publisher(for: .qlaunchpadSelectSettingsTab)) { note in
            if let raw = note.userInfo?["tab"] as? String,
               let tab = SettingsTab(rawValue: raw) {
                selection = tab
            }
        }
    }
}

private struct SidebarTabButton: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                SettingsIconBadge(symbol: tab.symbol, colors: tab.badgeColors, size: 22)
                Text(tab.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.86))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.16)
                            : (isHovering ? Color.primary.opacity(0.05) : Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.28) : Color.clear,
                        lineWidth: 0.75
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct SettingsIconBadge: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: colors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: symbol)
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: colors.first?.opacity(0.28) ?? .clear, radius: 3, y: 1)
    }
}

private struct SettingsSidebarBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Reusable Card System

private struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                content()
            }
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.75)
            )
        }
    }
}

private struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

private struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor).opacity(0.42))
            .frame(height: 0.75)
            .padding(.leading, 14)
    }
}

// MARK: - Tab 1: General & Triggers

private struct GeneralSettingsView: View {
    @ObservedObject var store: AppStore
    @ObservedObject private var language = LocalizationManager.shared
    @AppStorage(QLaunchpadPreferences.showMenuBarIconKey)
    private var showMenuBarIcon = QLaunchpadPreferences.defaultShowMenuBarIcon
    @AppStorage(QLaunchpadPreferences.showDockIconKey)
    private var showDockIcon = QLaunchpadPreferences.defaultShowDockIcon
    @AppStorage(QLaunchpadPreferences.followCursorScreenKey)
    private var followCursorScreen = QLaunchpadPreferences.defaultFollowCursorScreen
    @AppStorage(HotCornerPreferences.positionKey)
    private var hotCornerPosition = HotCornerPreferences.defaultPosition.rawValue
    @AppStorage(HotCornerPreferences.toggleEnabledKey)
    private var hotCornerToggleEnabled = HotCornerPreferences.defaultToggleEnabled
    @AppStorage(HotCornerPreferences.dwellPresetKey)
    private var hotCornerDwellPreset = HotCornerPreferences.defaultDwellPreset.rawValue
    @AppStorage(TrackpadGesturePreferences.modeKey)
    private var trackpadGestureMode = TrackpadGesturePreferences.defaultMode.rawValue
    @ObservedObject private var trackpadGestures = LaunchpadGestureCenter.shared
    @State private var launchAtLogin = false
    @State private var launchAtLoginNeedsApproval = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                SettingsCard(title: L10n.tr("settings.section.triggers")) {
                    // Global Hotkey
                    HotKeyRecorderRow()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)

                    SettingsRowDivider()

                    // Hot Corner
                    SettingsRow(
                        title: L10n.tr("settings.hotCorner.position"),
                        detail: L10n.tr("settings.hotCorner.detail")
                    ) {
                        Picker(
                            "",
                            selection: Binding(
                                get: { HotCornerPosition(rawValue: hotCornerPosition) ?? .none },
                                set: {
                                    hotCornerPosition = $0.rawValue
                                    NotificationCenter.default.post(name: .qlaunchpadHotCornerChanged, object: nil)
                                }
                            )
                        ) {
                            ForEach(HotCornerPosition.allCases) { corner in
                                Text(corner.title).tag(corner)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 140)
                    }

                    if (HotCornerPosition(rawValue: hotCornerPosition) ?? .none) != .none {
                        SettingsRowDivider()

                        SettingsRow(
                            title: L10n.tr("settings.hotCorner.toggle"),
                            detail: L10n.tr("settings.hotCorner.toggle.detail")
                        ) {
                            Toggle("", isOn: $hotCornerToggleEnabled)
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }

                        SettingsRowDivider()

                        SettingsRow(title: L10n.tr("settings.hotCorner.dwell")) {
                            Picker(
                                "",
                                selection: Binding(
                                    get: { HotCornerDwellPreset(rawValue: hotCornerDwellPreset) ?? .balanced },
                                    set: {
                                        hotCornerDwellPreset = $0.rawValue
                                        NotificationCenter.default.post(name: .qlaunchpadHotCornerChanged, object: nil)
                                    }
                                )
                            ) {
                                ForEach(HotCornerDwellPreset.allCases) { preset in
                                    Text(preset.title).tag(preset)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 240)
                        }
                    }

                    SettingsRowDivider()

                    // Trackpad Pinch
                    VStack(alignment: .leading, spacing: 8) {
                        SettingsRow(
                            title: L10n.tr("settings.trackpad.title"),
                            detail: L10n.tr("settings.trackpad.detail")
                        ) {
                            Picker("", selection: $trackpadGestureMode) {
                                ForEach(TrackpadGestureMode.allCases) { mode in
                                    Text(mode.title).tag(mode.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 160)
                        }

                        if trackpadGestureMode != TrackpadGestureMode.disabled.rawValue {
                            Text(L10n.tr(trackpadGestures.unavailable ? "settings.trackpad.unavailable" : "settings.trackpad.compatibility"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 8)
                        }

                        if !trackpadGestures.unavailable, !trackpadGestures.canInterceptSystemSpread,
                           let mode = TrackpadGestureMode(rawValue: trackpadGestureMode),
                           mode == .fourOrFive || mode == .five {
                            HStack(spacing: 10) {
                                Text(L10n.tr("settings.trackpad.desktopPermission"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                Button(L10n.tr("settings.trackpad.openAccessibility")) {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 10)
                        }
                    }
                }

                SettingsCard(title: L10n.tr("settings.section.startup")) {
                    SettingsRow(
                        title: L10n.tr("settings.launchAtLogin"),
                        detail: launchAtLoginNeedsApproval
                            ? L10n.tr("settings.launchAtLogin.approval")
                            : L10n.tr("settings.launchAtLogin.detail")
                    ) {
                        Toggle("", isOn: launchAtLoginBinding)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    SettingsRowDivider()

                    SettingsRow(
                        title: L10n.tr("settings.dockIcon"),
                        detail: L10n.tr("settings.dockIcon.detail")
                    ) {
                        Toggle("", isOn: $showDockIcon)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .onChange(of: showDockIcon) { _, _ in notifyAppearanceChanged() }
                    }

                    SettingsRowDivider()

                    SettingsRow(title: L10n.tr("settings.menuBarIcon")) {
                        Toggle("", isOn: $showMenuBarIcon)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .onChange(of: showMenuBarIcon) { _, _ in notifyAppearanceChanged() }
                    }

                    SettingsRowDivider()

                    SettingsRow(
                        title: L10n.tr("settings.followCursorScreen"),
                        detail: L10n.tr("settings.followCursorScreen.detail")
                    ) {
                        Toggle("", isOn: $followCursorScreen)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                SettingsCard(title: L10n.tr("settings.section.language")) {
                    SettingsRow(
                        title: L10n.tr("settings.language"),
                        detail: language.selection == .system
                            ? L10n.tr("settings.language.following", language.effectiveLanguage.displayName)
                            : nil
                    ) {
                        Picker("", selection: $language.selection) {
                            ForEach(AppLanguage.allCases) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 150)
                    }
                }
            }
            .padding(22)
        }
        .onAppear(perform: refreshLaunchAtLogin)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshLaunchAtLogin()
        }
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { launchAtLogin }, set: { setLaunchAtLogin($0) })
    }

    private func refreshLaunchAtLogin() {
        launchAtLoginNeedsApproval = LaunchAtLogin.needsApproval
        launchAtLogin = LaunchAtLogin.isEnabled || launchAtLoginNeedsApproval
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LaunchAtLogin.setEnabled(enabled)
            refreshLaunchAtLogin()
            if enabled, LaunchAtLogin.needsApproval {
                NotificationCenter.default.post(name: .qlaunchpadDismiss, object: nil)
                LaunchAtLogin.openSystemSettings()
            }
        } catch {
            refreshLaunchAtLogin()
            let alert = NSAlert()
            alert.messageText = L10n.tr("error.loginItem.title")
            alert.informativeText = L10n.tr("error.loginItem.message", error.localizedDescription)
            alert.addButton(withTitle: L10n.tr("common.ok"))
            if let window = NSApp.keyWindow ?? NSApp.mainWindow {
                alert.beginSheetModal(for: window)
            } else {
                alert.runModal()
            }
        }
    }

    private func notifyAppearanceChanged() {
        NotificationCenter.default.post(name: .qlaunchpadAppearanceChanged, object: nil)
    }
}

// MARK: - Tab 2: Appearance, Display Mode & Metal Rendering

private struct AppearanceSettingsView: View {
    @ObservedObject var store: AppStore
    @AppStorage(LaunchGlassDisplayMode.defaultsKey)
    private var displayModeRaw = LaunchGlassDisplayMode.defaultMode.rawValue
    @AppStorage(FolderLayoutStyle.defaultsKey)
    private var folderStyleRaw = FolderLayoutStyle.defaultStyle.rawValue
    @AppStorage(IconScalePreferences.defaultsKey)
    private var iconScale = IconScalePreferences.defaultScale
    @AppStorage("showLabels") private var showLabels = true
    @AppStorage(AppLabelSize.defaultsKey) private var appLabelSize = AppLabelSize.defaultSize
    @AppStorage(LaunchpadSearchFieldSize.defaultsKey)
    private var searchFieldSize = LaunchpadSearchFieldSize.defaultSize.rawValue
    @AppStorage(GridLayoutPreset.defaultsKey)
    private var gridLayoutPreset = GridLayoutPreset.defaultPreset.rawValue
    @AppStorage(GridLayoutPreset.canvasArrangementKey)
    private var canvasArrangement = InfiniteCanvasMetrics.Arrangement.grid
    @AppStorage(GridLayoutPreset.canvasHoverMagnificationKey)
    private var canvasHoverMagnification = GridLayoutPreset.defaultCanvasHoverMagnification
    @AppStorage(AppStore.freePlacementEnabledKey)
    private var freePlacementEnabled = false
    @AppStorage(IconRenderQuality.defaultsKey)
    private var iconRenderQuality = IconRenderQuality.defaultQuality.rawValue
    @AppStorage(LaunchpadBackgroundPreferences.modeKey)
    private var backgroundMode = LaunchpadBackgroundMode.defaultMode.rawValue
    @AppStorage(LaunchpadBackgroundPreferences.customImagePathKey)
    private var customBackgroundPath = ""
    @AppStorage(LaunchpadBackgroundPreferences.blurAmountKey)
    private var backgroundBlurAmount = LaunchpadBackgroundPreferences.defaultBlurAmount
    @AppStorage(LaunchpadAnimationStyle.defaultsKey)
    private var presentationAnimationStyle = LaunchpadAnimationStyle.fly.rawValue

    private var activeDisplayMode: LaunchGlassDisplayMode {
        LaunchGlassDisplayMode(rawValue: displayModeRaw) ?? .fullscreen
    }

    private var activeFolderStyle: FolderLayoutStyle {
        FolderLayoutStyle(rawValue: folderStyleRaw) ?? .classic
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // Visual Dual Display-Mode Picker
                SettingsCard(title: L10n.tr("settings.displayMode")) {
                    HStack(spacing: 12) {
                        DisplayModePreviewCard(
                            mode: .fullscreen,
                            isSelected: activeDisplayMode == .fullscreen
                        ) {
                            displayModeRaw = LaunchGlassDisplayMode.fullscreen.rawValue
                            LaunchGlassDisplayMode.current = .fullscreen
                        }
                        DisplayModePreviewCard(
                            mode: .floating,
                            isSelected: activeDisplayMode == .floating
                        ) {
                            displayModeRaw = LaunchGlassDisplayMode.floating.rawValue
                            LaunchGlassDisplayMode.current = .floating
                        }
                    }
                    .padding(14)
                }

                // Visual 3-Style Folder Card Picker
                SettingsCard(title: L10n.tr("settings.folderStyle")) {
                    HStack(spacing: 10) {
                        ForEach(FolderLayoutStyle.allCases) { style in
                            FolderStylePreviewCard(
                                style: style,
                                isSelected: activeFolderStyle == style
                            ) {
                                folderStyleRaw = style.rawValue
                                FolderLayoutStyle.current = style
                            }
                        }
                    }
                    .padding(14)
                }

                // Grid & Labels
                SettingsCard(title: L10n.tr("settings.section.display")) {
                    SettingsRow(title: L10n.tr("settings.layout")) {
                        Picker("", selection: $gridLayoutPreset) {
                            ForEach(GridLayoutPreset.menuGroups.indices, id: \.self) { groupIndex in
                                if groupIndex > 0 { Divider() }
                                ForEach(GridLayoutPreset.menuGroups[groupIndex]) { preset in
                                    Text(preset.title).tag(preset.rawValue)
                                }
                            }
                        }
                        .labelsHidden()
                        .frame(width: 175)
                        .onChange(of: gridLayoutPreset) { _, _ in
                            NotificationCenter.default.post(name: .qlaunchpadGridLayoutChanged, object: nil)
                        }
                    }

                    SettingsRowDivider()

                    // Global Icon Scale Slider (applies to both desktop & opened folders)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(L10n.tr("settings.iconScale"))
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            if abs(iconScale - IconScalePreferences.defaultScale) > 0.01 {
                                Button(L10n.tr("settings.iconScale.reset")) {
                                    iconScale = IconScalePreferences.defaultScale
                                    NotificationCenter.default.post(name: .qlaunchpadGridLayoutChanged, object: nil)
                                }
                                .buttonStyle(.borderless)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color.accentColor)
                            }
                            Text("\(Int((iconScale * 100).rounded()))%")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }
                        Slider(
                            value: $iconScale,
                            in: IconScalePreferences.minimumScale...IconScalePreferences.maximumScale,
                            step: 0.05
                        )
                        .onChange(of: iconScale) { _, _ in
                            NotificationCenter.default.post(name: .qlaunchpadGridLayoutChanged, object: nil)
                        }
                        Text(L10n.tr("settings.iconScale.detail"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)

                    SettingsRowDivider()

                    if GridLayoutPreset(rawValue: gridLayoutPreset)?.isInfiniteCanvas == true {
                        SettingsRow(title: L10n.tr("settings.canvasArrangement")) {
                            Picker("", selection: $canvasArrangement) {
                                Text(L10n.tr("settings.canvasArrangement.grid")).tag(InfiniteCanvasMetrics.Arrangement.grid)
                                Text(L10n.tr("settings.canvasArrangement.starRing")).tag(InfiniteCanvasMetrics.Arrangement.starRing)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 175)
                        }

                        SettingsRowDivider()

                        SettingsRow(title: L10n.tr("settings.canvasHoverMagnification")) {
                            Toggle("", isOn: $canvasHoverMagnification)
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }
                    } else {
                        SettingsRow(title: L10n.tr("settings.iconArrangement")) {
                            Picker("", selection: Binding(
                                get: { freePlacementEnabled },
                                set: { store.setFreePlacementEnabled($0) }
                            )) {
                                Text(L10n.tr("settings.compactPlacement")).tag(false)
                                Text(L10n.tr("settings.freePlacement")).tag(true)
                            }
                            .labelsHidden()
                            .frame(width: 175)
                        }
                    }

                    SettingsRowDivider()

                    SettingsRow(title: L10n.tr("settings.showAppNames")) {
                        Toggle("", isOn: $showLabels)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    SettingsRowDivider()

                    SettingsRow(title: L10n.tr("settings.appLabelSize")) {
                        Picker("", selection: $appLabelSize) {
                            ForEach(AppLabelSize.allCases, id: \.self) { size in
                                Text(L10n.tr("settings.appLabelSize." + size.rawValue)).tag(size)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 175)
                        .disabled(!showLabels)
                    }

                    SettingsRowDivider()

                    SettingsRow(title: L10n.tr("settings.searchFieldSize")) {
                        Picker("", selection: $searchFieldSize) {
                            ForEach(LaunchpadSearchFieldSize.allCases, id: \.self) { size in
                                Text(L10n.tr("settings.searchFieldSize." + size.rawValue)).tag(size.rawValue)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 175)
                        .onChange(of: searchFieldSize) { _, _ in
                            NotificationCenter.default.post(name: .qlaunchpadSearchFieldSizeChanged, object: nil)
                        }
                    }
                }

                // Background & Animation
                SettingsCard(title: L10n.tr("settings.section.background")) {
                    SettingsRow(
                        title: L10n.tr("settings.animation"),
                        detail: L10n.tr("settings.animation.detail")
                    ) {
                        Picker("", selection: $presentationAnimationStyle) {
                            ForEach(LaunchpadAnimationStyle.selectableStyles) { style in
                                Text(style.title).tag(style.rawValue)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 175)
                    }

                    SettingsRowDivider()

                    SettingsRow(
                        title: L10n.tr("settings.background.mode"),
                        detail: LaunchpadBackgroundMode(rawValue: backgroundMode)?.detail
                    ) {
                        Picker("", selection: $backgroundMode) {
                            ForEach(LaunchpadBackgroundMode.allCases) { mode in
                                Text(mode.title).tag(mode.rawValue)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 175)
                        .onChange(of: backgroundMode) { _, _ in notifyBackgroundChanged() }
                    }

                    SettingsRowDivider()

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(L10n.tr("settings.background.blur"))
                                .font(.system(size: 13, weight: .medium))
                            Spacer()
                            Text("\(Int(backgroundBlurAmount.rounded()))")
                                .font(.system(size: 12, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                        }
                        Slider(
                            value: $backgroundBlurAmount,
                            in: LaunchpadBackgroundPreferences.minimumBlurAmount...LaunchpadBackgroundPreferences.maximumBlurAmount
                        )
                        .onChange(of: backgroundBlurAmount) { _, _ in notifyBackgroundChanged() }
                        Text(L10n.tr("settings.background.blur.detail"))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)

                    if LaunchpadBackgroundMode(rawValue: backgroundMode) == .custom {
                        SettingsRowDivider()
                        SettingsRow(
                            title: customBackgroundName,
                            detail: customBackgroundDetail
                        ) {
                            Button(L10n.tr("common.choose")) {
                                chooseCustomBackground()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }

                // Metal Rendering Quality
                SettingsCard(title: L10n.tr("settings.renderQuality")) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            ForEach(IconRenderQuality.allCases) { quality in
                                let isSelected = iconRenderQuality == quality.rawValue
                                Button {
                                    guard !store.isApplyingRenderQuality else { return }
                                    iconRenderQuality = quality.rawValue
                                    UserDefaults.standard.set(quality.rawValue, forKey: IconRenderQuality.defaultsKey)
                                    NotificationCenter.default.post(name: .qlaunchpadRenderQualityChanged, object: nil)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(quality.title)
                                                .font(.system(size: 12.5, weight: .semibold))
                                            Spacer()
                                            if isSelected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(Color.accentColor)
                                            }
                                        }
                                        Text(quality.detail)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(isSelected ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.03))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? Color.accentColor.opacity(0.55) : Color(nsColor: .separatorColor).opacity(0.45),
                                                lineWidth: isSelected ? 1.25 : 0.75
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(store.isApplyingRenderQuality)
                            }
                        }

                        if store.isApplyingRenderQuality {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text(L10n.tr("settings.renderQuality.applying"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(14)
                }
            }
            .padding(22)
        }
    }

    private func notifyBackgroundChanged() {
        NotificationCenter.default.post(name: .qlaunchpadBackgroundChanged, object: nil)
    }

    private var customBackgroundName: String {
        guard !customBackgroundPath.isEmpty else {
            return L10n.tr("settings.background.custom.choose")
        }
        return URL(fileURLWithPath: customBackgroundPath).lastPathComponent
    }

    private var customBackgroundDetail: String {
        if customBackgroundPath.isEmpty {
            return L10n.tr("settings.background.custom.missing")
        } else if !FileManager.default.fileExists(atPath: customBackgroundPath) {
            return L10n.tr("settings.background.custom.unavailable")
        }
        return L10n.tr("settings.background.custom.instructions")
    }

    private func chooseCustomBackground() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        let completionHandler: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            Self.applyCustomBackground(at: url)
        }

        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window, completionHandler: completionHandler)
        } else if panel.runModal() == .OK, let url = panel.url {
            Self.applyCustomBackground(at: url)
        }
    }

    private static func applyCustomBackground(at url: URL) {
        let modeWasCustom = LaunchpadBackgroundPreferences.mode == .custom
        UserDefaults.standard.set(url.path, forKey: LaunchpadBackgroundPreferences.customImagePathKey)
        UserDefaults.standard.set(LaunchpadBackgroundMode.custom.rawValue, forKey: LaunchpadBackgroundPreferences.modeKey)
        if modeWasCustom {
            NotificationCenter.default.post(name: .qlaunchpadBackgroundChanged, object: nil)
        }
    }
}

private struct FolderStylePreviewCard: View {
    let style: FolderLayoutStyle
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    private var previewWidthRatio: CGFloat {
        switch style {
        case .compact: 0.64
        case .classic: 0.78
        case .spacious: 0.90
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { geo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.14, green: 0.26, blue: 0.54),
                                        Color(red: 0.34, green: 0.22, blue: 0.58),
                                        Color(red: 0.14, green: 0.42, blue: 0.64)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )

                        VStack(spacing: 4) {
                            Capsule()
                                .fill(Color.white.opacity(0.80))
                                .frame(width: 28, height: 3.5)

                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.50), lineWidth: 0.75)
                                )
                                .overlay(
                                    VStack(spacing: style == .spacious ? 3.5 : 4.5) {
                                        ForEach(0..<min(style.rows, 3), id: \.self) { _ in
                                            HStack(spacing: style == .spacious ? 3.5 : 4.5) {
                                                ForEach(0..<style.columns, id: \.self) { _ in
                                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                                        .fill(Color.white.opacity(0.88))
                                                        .frame(
                                                            width: style == .spacious ? 6 : 7,
                                                            height: style == .spacious ? 6 : 7
                                                        )
                                                }
                                            }
                                        }
                                    }
                                    .padding(6)
                                )
                                .frame(
                                    width: max(48, geo.size.width * previewWidthRatio),
                                    height: style == .spacious ? 44 : 38
                                )
                                .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
                        }
                    }
                }
                .frame(height: 66)

                HStack(spacing: 4) {
                    Text(style.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(style.matrixLabel)
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
                }

                Text(style.detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : (isHovering ? Color.primary.opacity(0.04) : Color.primary.opacity(0.02)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.60) : Color(nsColor: .separatorColor).opacity(0.45),
                        lineWidth: isSelected ? 1.4 : 0.75
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

private struct DisplayModePreviewCard: View {
    let mode: LaunchGlassDisplayMode
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                // Miniature visual illustration of Fullscreen vs Floating Liquid Glass
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.16, green: 0.28, blue: 0.56),
                                    Color(red: 0.36, green: 0.24, blue: 0.62),
                                    Color(red: 0.14, green: 0.44, blue: 0.68)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    if mode == .fullscreen {
                        miniGrid(columns: 5, rows: 3, dotSize: 10)
                            .padding(14)
                    } else {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(.ultraThinMaterial)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.45), lineWidth: 0.8)
                            )
                            .overlay(
                                miniGrid(columns: 4, rows: 2, dotSize: 9)
                                    .padding(10)
                            )
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .shadow(color: .black.opacity(0.32), radius: 8, y: 3)
                    }
                }
                .frame(height: 82)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                HStack(spacing: 6) {
                    Text(mode.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.4))
                }

                Text(mode.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.10) : (isHovering ? Color.primary.opacity(0.04) : Color.primary.opacity(0.02)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color.accentColor.opacity(0.60) : Color(nsColor: .separatorColor).opacity(0.45),
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }

    private func miniGrid(columns: Int, rows: Int, dotSize: CGFloat) -> some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(Color.white.opacity(0.35))
                .frame(width: 44, height: 4)
            ForEach(0..<rows, id: \.self) { _ in
                HStack(spacing: 8) {
                    ForEach(0..<columns, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.white.opacity(0.84))
                            .frame(width: dotSize, height: dotSize)
                    }
                }
            }
        }
    }
}

// MARK: - HotKey Recorder

private struct HotKeyRecorderRow: View {
    @AppStorage(LaunchpadHotKeyPreferences.enabledKey)
    private var isEnabled = LaunchpadHotKeyPreferences.defaultEnabled
    @AppStorage(LaunchpadHotKeyPreferences.keyCodeKey)
    private var keyCode = LaunchpadHotKeyPreferences.defaultKeyCode
    @AppStorage(LaunchpadHotKeyPreferences.modifiersKey)
    private var modifiers = LaunchpadHotKeyPreferences.defaultModifiers
    @ObservedObject private var hotKeys = LaunchpadHotKeyCenter.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(L10n.tr("settings.keyboard.toggle"))
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                HotKeyRecorder(
                    isEnabled: $isEnabled,
                    keyCode: $keyCode,
                    modifiers: $modifiers
                )
                .frame(width: 138, height: 28)

                if isEnabled {
                    Button {
                        isEnabled = false
                        LaunchpadHotKeyPreferences.clear()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L10n.tr("settings.keyboard.clearHint"))
                }
            }
            if !isEnabled {
                Text(L10n.tr("settings.keyboard.disabledDetail"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if hotKeys.showsRegistrationError {
                Text(L10n.tr("settings.keyboard.registerFailed"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L10n.tr("settings.keyboard.detail"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct HotKeyRecorder: NSViewRepresentable {
    @Binding var isEnabled: Bool
    @Binding var keyCode: Int
    @Binding var modifiers: Int

    func makeNSView(context: Context) -> HotKeyRecorderNSView {
        let view = HotKeyRecorderNSView()
        view.isEnabled = isEnabled
        view.keyCode = UInt16(clamping: keyCode)
        view.modifiers = NSEvent.ModifierFlags(rawValue: UInt(modifiers))
        view.onChange = { keyCode, modifiers in
            self.keyCode = Int(keyCode)
            self.modifiers = Int(modifiers.rawValue)
            self.isEnabled = true
            LaunchpadHotKeyPreferences.set(keyCode: keyCode, modifiers: modifiers)
        }
        view.onClear = {
            self.isEnabled = false
            LaunchpadHotKeyPreferences.clear()
        }
        return view
    }

    func updateNSView(_ nsView: HotKeyRecorderNSView, context: Context) {
        nsView.isEnabled = isEnabled
        nsView.keyCode = UInt16(clamping: keyCode)
        nsView.modifiers = NSEvent.ModifierFlags(rawValue: UInt(modifiers))
        nsView.needsDisplay = true
    }
}

private final class HotKeyRecorderNSView: NSView {
    var isEnabled: Bool = LaunchpadHotKeyPreferences.defaultEnabled
    var keyCode: UInt16 = UInt16(LaunchpadHotKeyPreferences.defaultKeyCode)
    var modifiers = NSEvent.ModifierFlags(rawValue: UInt(LaunchpadHotKeyPreferences.defaultModifiers))
    var onChange: ((UInt16, NSEvent.ModifierFlags) -> Void)?
    var onClear: (() -> Void)?

    private var isRecording = false

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        isRecording = true
        window?.makeFirstResponder(self)
        NotificationCenter.default.post(
            name: .qlaunchpadHotKeyRecordingChanged,
            object: nil,
            userInfo: ["recording": true]
        )
        needsDisplay = true
    }

    override func cancelOperation(_ sender: Any?) {
        endRecording()
    }

    override func keyDown(with event: NSEvent) {
        guard !event.isARepeat else { return }
        if event.keyCode == 53 {
            endRecording()
            return
        }

        let shortcutModifiers = event.modifierFlags
            .intersection(LaunchpadHotKeyPreferences.shortcutModifierMask)

        if shortcutModifiers.isEmpty && (event.keyCode == 51 || event.keyCode == 117) {
            isEnabled = false
            onClear?()
            endRecording()
            return
        }

        let allowsBare = LaunchpadHotKeyPreferences.allowsModifierlessKey(event.keyCode)
        guard !shortcutModifiers.isEmpty || allowsBare else { return }

        keyCode = event.keyCode
        modifiers = shortcutModifiers
        isEnabled = true
        onChange?(keyCode, modifiers)
        endRecording()
    }

    private func endRecording() {
        guard isRecording else {
            window?.makeFirstResponder(nil)
            return
        }
        isRecording = false
        NotificationCenter.default.post(
            name: .qlaunchpadHotKeyRecordingChanged,
            object: nil,
            userInfo: ["recording": false]
        )
        window?.makeFirstResponder(nil)
        needsDisplay = true
    }

    override func resignFirstResponder() -> Bool {
        if isRecording {
            isRecording = false
            NotificationCenter.default.post(
                name: .qlaunchpadHotKeyRecordingChanged,
                object: nil,
                userInfo: ["recording": false]
            )
            needsDisplay = true
        }
        return super.resignFirstResponder()
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let background = isRecording
            ? NSColor.controlAccentColor.withAlphaComponent(0.10)
            : NSColor.textBackgroundColor.withAlphaComponent(0.65)
        background.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7).fill()

        let border = isRecording ? NSColor.controlAccentColor : NSColor.separatorColor
        border.setStroke()
        let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
        path.lineWidth = isRecording ? 1.75 : 0.85
        path.stroke()

        let title = isRecording
            ? L10n.tr("settings.keyboard.record")
            : LaunchpadHotKeyPreferences.displayName(
                keyCode: keyCode,
                modifiers: modifiers,
                enabled: isEnabled
            )
        let textColor: NSColor = isRecording
            ? .controlAccentColor
            : (isEnabled ? .labelColor : .secondaryLabelColor)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: textColor
        ]
        let size = title.size(withAttributes: attributes)
        title.draw(
            at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2),
            withAttributes: attributes
        )
    }
}

// MARK: - Tab 3: Applications, Layout Profiles & Cache

private struct ApplicationSettingsView: View {
    @ObservedObject var store: AppStore
    @State private var selectedSource: String?
    @State private var importStatusMessage: String?
    @State private var didClearCache = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                SettingsCard(title: L10n.tr("settings.apps.sources")) {
                    HStack {
                        Text(L10n.tr("settings.apps.count"))
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                        Text("\(store.apps.count)")
                            .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)

                    SettingsRowDivider()

                    ApplicationSourceList(
                        items: sourceItems,
                        selection: $selectedSource,
                        isLoading: store.isLoading,
                        onAdd: addSource,
                        onRemove: removeSelectedSource,
                        onRescan: { store.load() },
                        onReveal: revealSource
                    )
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                }

                SettingsCard(title: L10n.tr("settings.apps.hidden")) {
                    SettingsRow(title: L10n.tr("settings.apps.showHidden")) {
                        Toggle("", isOn: $store.showHiddenAppsInSearch)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    SettingsRowDivider()

                    if store.hiddenApps.isEmpty {
                        VStack(spacing: 4) {
                            Text(L10n.tr("settings.apps.empty"))
                                .font(.system(size: 13, weight: .medium))
                            Text(L10n.tr("settings.apps.hideHint"))
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 88)
                    } else {
                        ForEach(Array(store.hiddenApps.enumerated()), id: \.element.id) { index, app in
                            if index > 0 { SettingsRowDivider() }
                            hiddenAppRow(app)
                        }
                    }
                }

                SettingsCard(title: L10n.tr("settings.section.userData")) {
                    HStack(spacing: 8) {
                        LayoutProfilePopUp(
                            profiles: store.layoutProfiles,
                            selection: layoutSelectorSelection
                        )
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .disabled(store.isLoading || store.apps.isEmpty)

                        Button(L10n.tr("common.new")) { promptCreateLayoutProfile() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(store.isLoading)

                        Button(L10n.tr("common.delete")) { promptDeleteLayoutProfile() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(
                                store.isLoading
                                    || store.apps.isEmpty
                                    || !store.canDeleteActiveLayoutProfile
                            )
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)

                    SettingsRowDivider()

                    SettingsRow(
                        title: L10n.tr("settings.layoutFile"),
                        detail: L10n.tr("settings.layoutFile.detail")
                    ) {
                        HStack(spacing: 8) {
                            Button(L10n.tr("common.export")) { exportLayoutFile() }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(store.isLoading || store.apps.isEmpty)
                            Button(L10n.tr("common.import")) { importLayoutFile() }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(store.isLoading || store.apps.isEmpty)
                        }
                    }

                    SettingsRowDivider()

                    SettingsRow(
                        title: L10n.tr("settings.macosSystemLayout"),
                        detail: L10n.tr("settings.macosSystemLayout.detail")
                    ) {
                        Button(L10n.tr("common.importPlain")) { importMacOSSystemLayout() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(store.isLoading || store.apps.isEmpty)
                    }

                    if let importStatusMessage {
                        SettingsRowDivider()
                        Text(importStatusMessage)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                    }
                }

                SettingsCard(title: L10n.tr("settings.section.cache")) {
                    SettingsRow(
                        title: L10n.tr("settings.cache.clear"),
                        detail: didClearCache
                            ? L10n.tr("settings.cache.cleared")
                            : L10n.tr("settings.cache.detail")
                    ) {
                        Button(L10n.tr("common.clear")) {
                            NotificationCenter.default.post(name: .qlaunchpadCacheClearRequested, object: nil)
                            didClearCache = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            .padding(22)
        }
    }

    private var sourceItems: [ApplicationSourceItem] {
        ApplicationSourceItem.systemDefaults() + ApplicationSourceItem.custom(
            paths: store.customApplicationSourcePaths
        )
    }

    private func hiddenAppRow(_ app: AppInfo) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(app.name).font(.system(size: 13, weight: .medium))
                Text(app.url.path)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button(L10n.tr("settings.apps.unhide")) { store.unhide(app) }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func addSource() {
        let panel = NSOpenPanel()
        panel.title = L10n.tr("panel.chooseAppFolder")
        panel.prompt = L10n.tr("common.add")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        presentFilePanel(panel) { url in
            guard let url else { return }
            store.addApplicationSource(url)
            selectedSource = url.standardizedFileURL.path
        }
    }

    private var layoutSelectorSelection: Binding<String> {
        Binding(
            get: { store.layoutSelectorID },
            set: { newID in
                do {
                    try store.selectLayoutSelector(newID)
                } catch {
                    presentAlert(title: L10n.tr("error.layout.switch"), message: profileErrorMessage(error))
                }
            }
        )
    }

    private var layoutBackupDirectoryLabel: String {
        let domain = Bundle.main.bundleIdentifier ?? (kCFPreferencesCurrentApplication as String)
        let folderName = LaunchpadPreferenceStore.layoutBackupFileURL(domain: domain)
            .deletingLastPathComponent()
            .lastPathComponent
        return L10n.tr("settings.appSupportPath", folderName)
    }

    private func promptCreateLayoutProfile() {
        let alert = NSAlert()
        alert.messageText = L10n.tr("layout.create.title")
        alert.informativeText = L10n.tr("layout.create.detail")
        alert.addButton(withTitle: L10n.tr("common.create"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))

        let field = NSTextField(string: suggestedNewLayoutName())
        field.placeholderString = L10n.tr("layout.name")
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        field.isEditable = true
        field.bezelStyle = .roundedBezel
        alert.accessoryView = field

        let complete: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .alertFirstButtonReturn else { return }
            do {
                try self.store.createLayoutProfile(named: field.stringValue)
            } catch {
                self.presentAlert(title: L10n.tr("error.layout.create"), message: self.profileErrorMessage(error))
            }
        }
        presentAlert(alert, completion: complete)
        DispatchQueue.main.async {
            field.currentEditor()?.selectAll(nil)
        }
    }

    private func promptDeleteLayoutProfile() {
        guard store.canDeleteActiveLayoutProfile else { return }
        let alert = NSAlert()
        alert.messageText = L10n.tr("layout.delete.title", localizedProfileName(id: store.activeLayoutProfileID, name: store.activeLayoutProfileName))
        alert.informativeText = L10n.tr("layout.delete.detail")
        alert.addButton(withTitle: L10n.tr("common.delete"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))
        presentAlert(alert) { response in
            guard response == .alertFirstButtonReturn else { return }
            do {
                try self.store.deleteLayoutProfile(self.store.activeLayoutProfileID)
            } catch {
                self.presentAlert(title: L10n.tr("error.layout.delete"), message: self.profileErrorMessage(error))
            }
        }
    }

    private func profileErrorMessage(_ error: Error) -> String {
        if let error = error as? LaunchpadLayoutProfileError {
            return L10n.profileError(error)
        }
        return layoutErrorMessage(error)
    }

    private func localizedProfileName(id: String, name: String) -> String {
        id == LaunchpadLayoutProfileStore.defaultProfileID ? L10n.tr("layout.profile.default") : name
    }

    private func suggestedNewLayoutName() -> String {
        let base = L10n.tr("layout.profile.new")
        let taken = Set(store.layoutProfiles.map(\.name))
        guard taken.contains(base) else { return base }
        var index = 2
        while taken.contains("\(base) \(index)") { index += 1 }
        return "\(base) \(index)"
    }

    private func exportLayoutFile() {
        guard !store.isLoading, !store.apps.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = L10n.tr("layout.export.title")
        panel.nameFieldStringValue = "LaunchGlass-layout.json"
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        presentFilePanel(panel) { url in
            guard let url else { return }
            do {
                let data = try LaunchpadLayoutDocument.makeEncoder(pretty: true).encode(store.exportLayout())
                try data.write(to: url, options: .atomic)
            } catch {
                presentAlert(title: L10n.tr("error.layout.export"), message: layoutErrorMessage(error))
            }
        }
    }

    private func importLayoutFile() {
        guard !store.isLoading, !store.apps.isEmpty else { return }
        importStatusMessage = nil
        let panel = NSOpenPanel()
        panel.title = L10n.tr("layout.import.title")
        panel.prompt = L10n.tr("common.open")
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        presentFilePanel(panel) { url in
            guard let url else { return }

            let document: LaunchpadLayoutDocument
            do {
                let data = try Data(contentsOf: url)
                try LaunchpadLayoutImporter.validateJSONSize(data)
                document = try LaunchpadLayoutDocument.makeDecoder().decode(
                    LaunchpadLayoutDocument.self,
                    from: data
                )
                try LaunchpadLayoutImporter.validate(document)
            } catch {
                presentAlert(title: L10n.tr("error.layout.read"), message: layoutErrorMessage(error))
                return
            }

            let alert = NSAlert()
            alert.messageText = L10n.tr("layout.import.confirm.title")
            alert.informativeText = L10n.tr("layout.import.confirm.detail", layoutBackupDirectoryLabel)
            alert.addButton(withTitle: L10n.tr("common.importPlain"))
            alert.addButton(withTitle: L10n.tr("common.cancel"))
            presentAlert(alert) { response in
                guard response == .alertFirstButtonReturn else { return }
                self.applyImportedLayout(document)
            }
        }
    }

    private func applyImportedLayout(_ document: LaunchpadLayoutDocument) {
        do {
            let report = try store.applyLayout(document, mode: .merge)
            importStatusMessage = L10n.tr(
                "layout.import.result",
                report.importedRootItems,
                report.skippedUnknown.count,
                report.appendedLeftover.count
            )
        } catch {
            importStatusMessage = nil
            presentAlert(title: L10n.tr("error.layout.import"), message: layoutErrorMessage(error))
        }
    }

    private func importMacOSSystemLayout() {
        guard !store.isLoading, !store.apps.isEmpty else { return }
        importStatusMessage = nil

        let document: LaunchpadLayoutDocument
        do {
            document = try MacOSLaunchpadReader.readLayoutDocument()
        } catch {
            presentAlert(title: L10n.tr("error.macosLayout.read"), message: layoutErrorMessage(error))
            return
        }

        let alert = NSAlert()
        alert.messageText = L10n.tr("layout.importSystem.confirm.title")
        alert.informativeText = L10n.tr("layout.importSystem.confirm.detail", layoutBackupDirectoryLabel)
        alert.addButton(withTitle: L10n.tr("common.importPlain"))
        alert.addButton(withTitle: L10n.tr("common.cancel"))
        presentAlert(alert) { response in
            guard response == .alertFirstButtonReturn else { return }
            self.applyImportedMacOSLayout(document)
        }
    }

    private func applyImportedMacOSLayout(_ document: LaunchpadLayoutDocument) {
        do {
            let report = try store.applyLayout(document, mode: .merge)
            importStatusMessage = L10n.tr(
                "layout.importSystem.result",
                report.importedRootItems,
                report.skippedUnknown.count,
                report.appendedLeftover.count
            )
        } catch {
            importStatusMessage = nil
            presentAlert(title: L10n.tr("error.layout.import"), message: layoutErrorMessage(error))
        }
    }

    private func layoutErrorMessage(_ error: Error) -> String {
        if let error = error as? MacOSLaunchpadError {
            switch error {
            case .databaseNotFound:
                return L10n.tr("error.macosLayout.notFound")
            case .emptyDatabase, .cannotOpenDatabase, .queryFailed:
                return error.localizedDescription
            }
        }
        guard let error = error as? LaunchpadLayoutError else {
            return error.localizedDescription
        }
        switch error {
        case .invalidKind:
            return L10n.tr("error.layout.invalidKind")
        case .unsupportedSchemaVersion:
            return L10n.tr("error.layout.unsupportedVersion")
        case .malformed(let reason):
            if reason == "application catalog is empty" {
                return L10n.tr("error.layout.catalogEmpty")
            }
            return L10n.tr("error.layout.malformed")
        case .limitExceeded(let limit):
            return L10n.tr(limit == "json" ? "error.layout.tooLarge" : "error.layout.limitExceeded")
        case .duplicateID:
            return L10n.tr("error.layout.duplicate")
        case .nestedFolder:
            return L10n.tr("error.layout.nestedFolder")
        case .itemHiddenOverlap:
            return L10n.tr("error.layout.hiddenOverlap")
        case .strictUnresolved:
            return L10n.tr("error.layout.unresolved")
        }
    }

    private func presentAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: L10n.tr("common.ok"))
        presentAlert(alert)
    }

    private func presentAlert(
        _ alert: NSAlert,
        completion: ((NSApplication.ModalResponse) -> Void)? = nil
    ) {
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: completion)
        } else if let completion {
            completion(alert.runModal())
        } else {
            alert.runModal()
        }
    }

    private func presentFilePanel(_ panel: NSSavePanel, completion: @escaping (URL?) -> Void) {
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            panel.beginSheetModal(for: window) { response in
                completion(response == .OK ? panel.url : nil)
            }
            return
        }
        panel.level = NSWindow.Level(rawValue: Int(NSWindow.Level.popUpMenu.rawValue) + 1)
        completion(panel.runModal() == .OK ? panel.url : nil)
    }

    private func removeSelectedSource() {
        guard let selectedSource,
              sourceItems.first(where: { $0.id == selectedSource })?.isRemovable == true,
              let index = store.customApplicationSourcePaths.firstIndex(of: selectedSource) else { return }
        store.removeApplicationSource(at: IndexSet(integer: index))
        self.selectedSource = nil
    }

    private func revealSource(_ item: ApplicationSourceItem) {
        let url = URL(fileURLWithPath: item.iconPath)
        guard FileManager.default.fileExists(atPath: url.path) else {
            NSSound.beep()
            return
        }
        NotificationCenter.default.post(name: .qlaunchpadDismiss, object: nil)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}

private struct LayoutProfilePopUp: NSViewRepresentable {
    var profiles: [LaunchpadLayoutProfile]
    @Binding var selection: String

    func makeCoordinator() -> Coordinator {
        Coordinator(selection: $selection)
    }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.autoenablesItems = false
        button.target = context.coordinator
        button.action = #selector(Coordinator.changed(_:))
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.selection = $selection
        button.removeAllItems()
        if button.menu == nil {
            button.menu = NSMenu()
        }
        guard let menu = button.menu else { return }

        let userHeader = NSMenuItem(title: L10n.tr("layout.user"), action: nil, keyEquivalent: "")
        userHeader.isEnabled = false
        menu.addItem(userHeader)
        for profile in profiles {
            let title = profile.id == LaunchpadLayoutProfileStore.defaultProfileID
                ? L10n.tr("layout.profile.default") : profile.name
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.representedObject = LaunchpadLayoutSelectorID.user(profile.id)
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let autoHeader = NSMenuItem(title: L10n.tr("layout.auto"), action: nil, keyEquivalent: "")
        autoHeader.isEnabled = false
        menu.addItem(autoHeader)
        for kind in LaunchpadAutoLayoutKind.allCases {
            let item = NSMenuItem(title: kind.localizedTitle, action: nil, keyEquivalent: "")
            item.representedObject = LaunchpadLayoutSelectorID.auto(kind)
            menu.addItem(item)
        }

        if let index = menu.items.firstIndex(where: { ($0.representedObject as? String) == selection }) {
            button.selectItem(at: index)
        }
    }

    final class Coordinator: NSObject {
        var selection: Binding<String>

        init(selection: Binding<String>) {
            self.selection = selection
        }

        @objc func changed(_ sender: NSPopUpButton) {
            guard let id = sender.selectedItem?.representedObject as? String else { return }
            selection.wrappedValue = id
            if selection.wrappedValue != id,
               let index = sender.itemArray.firstIndex(where: {
                   ($0.representedObject as? String) == selection.wrappedValue
               }) {
                sender.selectItem(at: index)
            }
        }
    }
}

// MARK: - Tab 4: AI Layout Interface

private struct AISettingsView: View {
    @ObservedObject private var language = LocalizationManager.shared
    @State private var promptText = ""
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                Text(L10n.tr("settings.ai.detail"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 12)

                Button {
                    copyPrompt()
                } label: {
                    Label(
                        didCopy ? L10n.tr("settings.ai.copied") : L10n.tr("settings.ai.copy"),
                        systemImage: didCopy ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }

            TextEditor(text: $promptText)
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.75)
                )
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            regeneratePrompt()
            didCopy = false
        }
        .onChange(of: language.selection) { _, _ in
            regeneratePrompt()
        }
    }

    private func regeneratePrompt() {
        promptText = LayoutOrganizePrompt.make(language: language.effectiveLanguage)
        didCopy = false
    }

    private func copyPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(promptText, forType: .string)
        didCopy = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            didCopy = false
        }
    }
}

// MARK: - Tab 5: About & Shortcuts

private struct AboutSettingsView: View {
    private var versionLabel: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "v\(short) (\(build))"
    }

    private var appIcon: NSImage {
        let bundleURL = Bundle.main.bundleURL
        if bundleURL.pathExtension == "app" {
            let systemIcon = NSWorkspace.shared.icon(forFile: bundleURL.path)
            if systemIcon.size.width > 0 { return systemIcon }
        }
        return QLaunchpadAppIcon.image ?? NSApplication.shared.applicationIconImage
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    Image(nsImage: appIcon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 84, height: 84)

                    Text("LaunchGlass")
                        .font(.system(size: 22, weight: .bold, design: .rounded))

                    Text(versionLabel)
                        .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))

                    Text(L10n.tr("about.tagline"))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)

                SettingsCard(title: L10n.tr("about.engineHeader")) {
                    featureRow(
                        symbol: "sparkles.rectangle.stack",
                        colors: [.blue, .indigo],
                        title: "Metal Display P3 (RGBA16Float)",
                        subtitle: L10n.tr("about.engineDetail")
                    )
                    SettingsRowDivider()
                    featureRow(
                        symbol: "macwindow.on.rectangle",
                        colors: [.purple, .pink],
                        title: L10n.tr("about.dualModeTitle"),
                        subtitle: L10n.tr("about.dualModeDetail")
                    )
                    SettingsRowDivider()
                    featureRow(
                        symbol: "folder.fill",
                        colors: [.cyan, .blue],
                        title: L10n.tr("about.folderTitle"),
                        subtitle: L10n.tr("about.folderDetail")
                    )
                }

                SettingsCard(title: L10n.tr("settings.section.keyboard")) {
                    shortcutRow(L10n.tr("settings.keyboard.close"), keys: "Esc")
                    SettingsRowDivider()
                    shortcutRow(L10n.tr("settings.keyboard.open"), keys: "Return")
                    SettingsRowDivider()
                    shortcutRow(L10n.tr("settings.keyboard.newFolder"), keys: "⌘N")
                    SettingsRowDivider()
                    shortcutRow(L10n.tr("settings.keyboard.jumpPage"), keys: "⌘1–⌘9 / Tab")
                    SettingsRowDivider()
                    shortcutRow(L10n.tr("settings.keyboard.lockDrag"), keys: L10n.tr("settings.keyboard.lockDragValue"))
                }
            }
            .padding(22)
        }
    }

    private func featureRow(
        symbol: String,
        colors: [Color],
        title: String,
        subtitle: String
    ) -> some View {
        HStack(spacing: 12) {
            SettingsIconBadge(symbol: symbol, colors: colors, size: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func shortcutRow(_ label: String, keys: String) -> some View {
        HStack {
            Text(label).font(.system(size: 12.5))
            Spacer()
            Text(keys)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}
