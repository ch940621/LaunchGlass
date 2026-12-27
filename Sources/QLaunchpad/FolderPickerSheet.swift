import AppKit
import QLaunchpadCore
import SwiftUI

/// Pure AppKit + CoreAnimation LaunchOS Liquid Glass floating folder card
/// rendered behind the Metal icon grid whenever a folder is opened.
/// Zero SwiftUI NSHostingView overhead and zero double-blur WindowServer stalls.
@MainActor
final class LiquidGlassFolderBackdropView: NSView {
    private let dimView = NSView()
    private let cardShadowContainer = NSView()
    private let cardEffectView = NSVisualEffectView()
    private let topHighlightLayer = CAGradientLayer()
    private let borderLayer = CAShapeLayer()
    private var isCardVisible = false

    private(set) var cardRect: CGRect = .zero
    static let cornerRadius: CGFloat = 34

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        alphaValue = 0
        isHidden = true

        dimView.wantsLayer = true
        dimView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.32).cgColor
        dimView.autoresizingMask = [.width, .height]
        addSubview(dimView)

        cardShadowContainer.wantsLayer = true
        cardShadowContainer.layer?.backgroundColor = NSColor.clear.cgColor
        cardShadowContainer.layer?.masksToBounds = false
        cardShadowContainer.layer?.shadowColor = NSColor.black.cgColor
        cardShadowContainer.layer?.shadowOpacity = 0.36
        cardShadowContainer.layer?.shadowRadius = 34
        cardShadowContainer.layer?.shadowOffset = CGSize(width: 0, height: -14)
        addSubview(cardShadowContainer)

        cardEffectView.material = .hudWindow
        cardEffectView.blendingMode = .withinWindow
        cardEffectView.state = .active
        cardEffectView.wantsLayer = true
        cardEffectView.layer?.cornerRadius = Self.cornerRadius
        cardEffectView.layer?.cornerCurve = .continuous
        cardEffectView.layer?.masksToBounds = true
        cardShadowContainer.addSubview(cardEffectView)

        topHighlightLayer.colors = [
            NSColor.white.withAlphaComponent(0.16).cgColor,
            NSColor.white.withAlphaComponent(0.04).cgColor,
            NSColor.black.withAlphaComponent(0.10).cgColor
        ]
        topHighlightLayer.locations = [0.0, 0.38, 1.0]
        topHighlightLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        topHighlightLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        cardEffectView.layer?.addSublayer(topHighlightLayer)

        borderLayer.fillColor = NSColor.clear.cgColor
        borderLayer.strokeColor = NSColor.white.withAlphaComponent(0.36).cgColor
        borderLayer.lineWidth = 1.15
        cardEffectView.layer?.addSublayer(borderLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        if !dimView.frame.equalTo(bounds) {
            dimView.frame = bounds
        }
        syncCardGeometry()
    }

    private func syncCardGeometry() {
        guard !cardRect.isEmpty else { return }
        let appKitRect = flippedAppKitRect(fromTopLeft: cardRect)
        if !cardShadowContainer.frame.equalTo(appKitRect) {
            cardShadowContainer.frame = appKitRect
        }
        let localBounds = NSRect(origin: .zero, size: appKitRect.size)
        if !cardEffectView.frame.equalTo(localBounds) {
            cardEffectView.frame = localBounds
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        topHighlightLayer.frame = localBounds
        let roundedPath = CGPath(
            roundedRect: localBounds.insetBy(dx: 0.6, dy: 0.6),
            cornerWidth: Self.cornerRadius,
            cornerHeight: Self.cornerRadius,
            transform: nil
        )
        borderLayer.frame = localBounds
        borderLayer.path = roundedPath
        cardShadowContainer.layer?.shadowPath = CGPath(
            roundedRect: localBounds,
            cornerWidth: Self.cornerRadius,
            cornerHeight: Self.cornerRadius,
            transform: nil
        )
        CATransaction.commit()
    }

    func updateCardRect(_ topLeftRect: CGRect) {
        guard !cardRect.equalTo(topLeftRect) else { return }
        cardRect = topLeftRect
        syncCardGeometry()
    }

    func setFolderVisible(_ visible: Bool, cardRect topLeftRect: CGRect, animated: Bool) {
        updateCardRect(topLeftRect)
        let stateChanged = (isCardVisible != visible)
        isCardVisible = visible
        guard stateChanged || !animated else { return }

        if visible {
            isHidden = false
            if animated {
                applyCardScale(0.94, animated: false)
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.28
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                    animator().alphaValue = 1
                }
                applyCardScale(1.0, animated: true)
            } else {
                applyCardScale(1.0, animated: false)
                alphaValue = 1
            }
        } else {
            if animated {
                applyCardScale(0.95, animated: true)
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.20
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    animator().alphaValue = 0
                }, completionHandler: { [weak self] in
                    Task { @MainActor [weak self] in
                        guard let self, !self.isCardVisible else { return }
                        self.isHidden = true
                        self.applyCardScale(1.0, animated: false)
                    }
                })
            } else {
                alphaValue = 0
                isHidden = true
                applyCardScale(1.0, animated: false)
            }
        }
    }

    private func applyCardScale(_ scale: CGFloat, animated: Bool) {
        guard let cardLayer = cardShadowContainer.layer else { return }
        let b = cardShadowContainer.bounds
        guard b.width > 1, b.height > 1 else { return }
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, b.midX, b.midY, 0)
        transform = CATransform3DScale(transform, scale, scale, 1)
        transform = CATransform3DTranslate(transform, -b.midX, -b.midY, 0)

        if animated {
            let anim = CABasicAnimation(keyPath: "transform")
            anim.fromValue = cardLayer.presentation()?.transform ?? cardLayer.transform
            anim.toValue = transform
            anim.duration = 0.28
            anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
            cardLayer.add(anim, forKey: "folderCardScale")
        } else {
            cardLayer.removeAnimation(forKey: "folderCardScale")
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cardLayer.transform = transform
        CATransaction.commit()
    }

    /// Convert a top-left-origin rect (Metal coordinates) into AppKit's bottom-left coordinates.
    private func flippedAppKitRect(fromTopLeft rect: CGRect) -> NSRect {
        NSRect(
            x: rect.origin.x,
            y: max(0, bounds.height - rect.maxY),
            width: rect.width,
            height: rect.height
        )
    }

    /// Computes a unified Liquid Glass card whose top band cleanly houses the
    /// folder title + `+` / `×` controls and whose body frames the Metal grid.
    static func computeCardRect(
        in bounds: CGSize,
        metrics: GridMetrics,
        searchFieldLayout: LaunchpadSearchFieldLayout
    ) -> CGRect {
        guard bounds.width > 100, bounds.height > 100 else { return .zero }
        let headerBandHeight: CGFloat = searchFieldLayout.size.height + 26
        let bottomPad: CGFloat = 28
        let sidePad: CGFloat = 34

        let desiredWidth = min(bounds.width - 56, max(metrics.gridWidth + sidePad * 2, 540))
        // Keep the folder header strictly INSIDE the top of the Liquid Glass card
        // even on large 2K/4K displays where `metrics.gridTop` sits lower.
        let minTop: CGFloat = max(20, searchFieldLayout.topInset - 14)
        let idealTop: CGFloat = max(minTop, metrics.gridTop - headerBandHeight)
        let desiredBottom = min(bounds.height - 58, metrics.gridTop + metrics.gridHeight + bottomPad)
        let desiredHeight = max(280, desiredBottom - idealTop)
        let x = round((bounds.width - desiredWidth) * 0.5)
        return CGRect(x: x, y: round(idealTop), width: round(desiredWidth), height: round(desiredHeight))
    }
}

// MARK: - New Folder / Add Apps Picker Sheet

struct FolderAppPickerSheet: View {
    @ObservedObject var store: AppStore
    let existingFolder: AppFolder?
    let onDismiss: () -> Void

    @State private var folderName: String
    @State private var selectedAppIDs: Set<String>
    @State private var query: String = ""

    init(
        store: AppStore,
        existingFolder: AppFolder?,
        preselectedAppIDs: Set<String> = [],
        onDismiss: @escaping () -> Void
    ) {
        self.store = store
        self.existingFolder = existingFolder
        self.onDismiss = onDismiss
        _folderName = State(initialValue: existingFolder?.name ?? L10n.tr("launchpad.folder"))
        _selectedAppIDs = State(
            initialValue: existingFolder.map { Set($0.appIDs) } ?? preselectedAppIDs
        )
    }

    private var candidateApps: [AppInfo] {
        let visibleApps = store.apps
            .filter { !store.hiddenAppIDs.contains($0.id) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let matcher = AppSearchMatcher(query: query)
        guard !matcher.isEmpty else { return visibleApps }
        return visibleApps.filter { app in
            matcher.rank(
                name: app.name,
                bundleIdentifier: app.bundleIdentifier,
                pinyin: app.pinyin
            ) != nil
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: existingFolder == nil ? "folder.badge.plus" : "folder.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        existingFolder == nil
                            ? L10n.tr("folderPicker.newTitle")
                            : L10n.tr("folderPicker.editTitle")
                    )
                    .font(.headline)
                    Text(L10n.tr("folderPicker.selectedCount", selectedAppIDs.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)

            Divider()

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(L10n.tr("launchpad.folderName"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField(L10n.tr("launchpad.folder"), text: $folderName)
                        .textFieldStyle(.roundedBorder)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(L10n.tr("folderPicker.searchApps"), text: $query)
                        .textFieldStyle(.plain)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
                )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(candidateApps) { app in
                        let isSelected = selectedAppIDs.contains(app.id)
                        Button {
                            if isSelected {
                                selectedAppIDs.remove(app.id)
                            } else {
                                selectedAppIDs.insert(app.id)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 28, height: 28)
                                Text(app.name)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 16))
                                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.5))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }

            Divider()

            HStack {
                if !selectedAppIDs.isEmpty {
                    Button(L10n.tr("common.clear")) {
                        selectedAppIDs.removeAll()
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(L10n.tr("common.cancel")) {
                    onDismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(
                    existingFolder == nil
                        ? L10n.tr("common.create")
                        : L10n.tr("common.save")
                ) {
                    commitSelection()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(selectedAppIDs.isEmpty)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 420, height: 480)
    }

    private func commitSelection() {
        let trimmedName = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? L10n.tr("launchpad.folder") : trimmedName
        if let existingFolder {
            store.renameFolder(existingFolder.id, to: finalName)
            store.setFolderMembers(folderID: existingFolder.id, appIDs: Array(selectedAppIDs))
        } else {
            if let created = store.createFolder(name: finalName, appIDs: Array(selectedAppIDs)) {
                store.enterFolder(created.id)
            }
        }
        onDismiss()
    }
}
