import AppKit
import Combine
import QLaunchpadCore
import SwiftUI

extension Notification.Name {
    static let qlaunchpadStoreChanged = Notification.Name("QLaunchpadStoreChanged")
    static let qlaunchpadLayoutDidChange = Notification.Name("com.qzrzz.qlaunchpad.layoutDidChange")
    static let qlaunchpadDismiss = Notification.Name("QLaunchpadDismiss")
    static let qlaunchpadPresentationChanged = Notification.Name("QLaunchpadPresentationChanged")
    static let qlaunchpadFocusSearch = Notification.Name("QLaunchpadFocusSearch")
    static let qlaunchpadSearchFieldSizeChanged = Notification.Name("QLaunchpadSearchFieldSizeChanged")
    static let qlaunchpadGridLayoutChanged = Notification.Name("QLaunchpadGridLayoutChanged")
    static let qlaunchpadCacheClearRequested = Notification.Name("QLaunchpadCacheClearRequested")
    static let qlaunchpadRenderQualityChanged = Notification.Name("QLaunchpadRenderQualityChanged")
    static let qlaunchpadBackgroundChanged = Notification.Name("QLaunchpadBackgroundChanged")
    static let qlaunchpadOpenOrganizer = Notification.Name("QLaunchpadOpenOrganizer")
    static let qlaunchpadEditFolderApps = Notification.Name("QLaunchpadEditFolderApps")
    /// Posted when a background icon bake finishes (may batch multiple).
    static let qlaunchpadIconTexturesUpdated = Notification.Name("QLaunchpadIconTexturesUpdated")
}

/// Overlay hosting view that only intercepts hits in the search / chrome regions.
final class PassthroughHostingView<Content: View>: NSHostingView<Content>, NSGestureRecognizerDelegate {
    var pageCount = 0
    var currentPage = 0
    var isSearching = false
    var isFolderOpen = false
    var folderHeaderTopInset: CGFloat?
    var searchFieldLayout = LaunchpadSearchFieldLayout()
    var onSelectPageAt: ((NSPoint) -> Void)?
    private var isScrubbingPages = false
    private var touchPagePan: NSPanGestureRecognizer?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard #available(macOS 27.0, *), window != nil, touchPagePan == nil else { return }
        let click = NSClickGestureRecognizer(target: self, action: #selector(touchSelectPage(_:)))
        click.buttonMask = 0
        let pan = NSPanGestureRecognizer(target: self, action: #selector(touchScrubPages(_:)))
        pan.buttonMask = 0
        pan.numberOfTouchesRequired = 1
        touchPagePan = pan
        for recognizer in [click, pan] as [NSGestureRecognizer] {
            recognizer.allowedTouchTypes = .direct
            recognizer.delegate = self
            addGestureRecognizer(recognizer)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                           shouldAttemptToRecognizeWith event: NSEvent) -> Bool {
        event.type == .directTouch
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: NSGestureRecognizer) -> Bool {
        var origin = gestureRecognizer.location(in: self)
        if let pan = gestureRecognizer as? NSPanGestureRecognizer {
            let translation = pan.translation(in: self)
            origin.x -= translation.x
            origin.y -= translation.y
        }
        return pageIndicatorEnabled && pageIndicatorRect.contains(origin)
    }

    func gestureRecognizer(_ gestureRecognizer: NSGestureRecognizer,
                           shouldRequireFailureOf other: NSGestureRecognizer) -> Bool {
        gestureRecognizer is NSClickGestureRecognizer && other === touchPagePan
    }

    @objc private func touchSelectPage(_ recognizer: NSClickGestureRecognizer) {
        guard recognizer.state == .ended else { return }
        onSelectPageAt?(recognizer.location(in: self))
    }

    @objc private func touchScrubPages(_ recognizer: NSPanGestureRecognizer) {
        switch recognizer.state {
        case .began, .changed, .ended:
            onSelectPageAt?(recognizer.location(in: self))
        default: break
        }
    }

    private var pageIndicatorEnabled: Bool {
        LaunchpadPageIndicatorHitArea.isEnabled(pageCount: pageCount, isSearching: isSearching)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if searchPadRect.contains(local) {
            return super.hitTest(point) ?? self
        }
        if pageIndicatorEnabled, pageIndicatorRect.contains(local) {
            return self
        }
        return nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if searchPadRect.contains(point) {
            isScrubbingPages = false
            super.mouseDown(with: event)
            return
        }
        if pageIndicatorEnabled, pageIndicatorRect.contains(point) {
            isScrubbingPages = true
            onSelectPageAt?(point)
            return
        }
        isScrubbingPages = false
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isScrubbingPages else {
            super.mouseDragged(with: event)
            return
        }
        onSelectPageAt?(convert(event.locationInWindow, from: nil))
    }

    override func mouseUp(with event: NSEvent) {
        guard isScrubbingPages else {
            super.mouseUp(with: event)
            return
        }
        onSelectPageAt?(convert(event.locationInWindow, from: nil))
        isScrubbingPages = false
    }

    private var searchPadRect: NSRect {
        let base = searchFieldLayout.hitRect(in: bounds, flipped: isFlipped)
        if isFolderOpen {
            // Cover the folder header title + Add Apps (+) + Close buttons aligned
            // directly inside the Liquid Glass folder card top band.
            let top = (folderHeaderTopInset ?? searchFieldLayout.topInset) - 10
            let height: CGFloat = 66
            let expandedWidth = min(bounds.width - 32, max(base.width + 200, 1220))
            let y = isFlipped ? bounds.minY + top : bounds.maxY - top - height
            return NSRect(
                x: (bounds.width - expandedWidth) * 0.5,
                y: y,
                width: expandedWidth,
                height: height
            )
        }
        return base
    }

    private var pageIndicatorRect: NSRect {
        LaunchpadPageIndicatorHitArea.rect(
            in: bounds,
            pageCount: pageCount,
            currentPage: currentPage,
            flipped: isFlipped
        )
    }
}

/// Hit testing for the page capsule. Layout numbers match `PageIndicator`.
enum LaunchpadPageIndicatorHitArea {
    static let dotWidth: CGFloat = 5
    static let activeDotWidth: CGFloat = 15
    static let dotHeight: CGFloat = 5
    static let spacing: CGFloat = 6
    static let horizontalPadding: CGFloat = 11
    static let verticalPadding: CGFloat = 7
    static let bottomInset: CGFloat = 36
    static let hitSlopX: CGFloat = 28
    static let hitSlopY: CGFloat = 24

    static func isEnabled(pageCount: Int, isSearching: Bool) -> Bool {
        pageCount > 1 && !isSearching
    }

    static func visualSize(pageCount: Int, currentPage: Int) -> NSSize {
        guard pageCount > 0 else { return .zero }
        var content: CGFloat = 0
        for index in 0..<pageCount {
            content += index == currentPage ? activeDotWidth : dotWidth
            if index + 1 < pageCount { content += spacing }
        }
        return NSSize(
            width: content + horizontalPadding * 2,
            height: dotHeight + verticalPadding * 2
        )
    }

    static func visualRect(
        in bounds: NSRect,
        pageCount: Int,
        currentPage: Int,
        flipped: Bool = false
    ) -> NSRect {
        let size = visualSize(pageCount: pageCount, currentPage: currentPage)
        let y = flipped
            ? bounds.height - bottomInset - size.height
            : bottomInset
        return NSRect(
            x: (bounds.width - size.width) / 2,
            y: y,
            width: size.width,
            height: size.height
        )
    }

    static func rect(
        in bounds: NSRect,
        pageCount: Int,
        currentPage: Int,
        flipped: Bool = false
    ) -> NSRect {
        visualRect(
            in: bounds,
            pageCount: pageCount,
            currentPage: currentPage,
            flipped: flipped
        ).insetBy(dx: -hitSlopX, dy: -hitSlopY)
    }

    static func pageIndex(
        at point: NSPoint,
        in bounds: NSRect,
        pageCount: Int,
        currentPage: Int,
        requireHitPad: Bool = true,
        flipped: Bool = false
    ) -> Int? {
        guard pageCount > 1 else { return nil }
        if requireHitPad {
            let pad = rect(
                in: bounds,
                pageCount: pageCount,
                currentPage: currentPage,
                flipped: flipped
            )
            guard pad.contains(point) else { return nil }
        }
        let centers = dotCenters(
            in: bounds,
            pageCount: pageCount,
            currentPage: currentPage,
            flipped: flipped
        )
        guard !centers.isEmpty else { return nil }
        var best = 0
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (index, center) in centers.enumerated() {
            let distance = abs(center - point.x)
            if distance < bestDistance {
                bestDistance = distance
                best = index
            }
        }
        return best
    }

    private static func dotCenters(
        in bounds: NSRect,
        pageCount: Int,
        currentPage: Int,
        flipped: Bool = false
    ) -> [CGFloat] {
        let visual = visualRect(
            in: bounds,
            pageCount: pageCount,
            currentPage: currentPage,
            flipped: flipped
        )
        var x = visual.minX + horizontalPadding
        var centers: [CGFloat] = []
        centers.reserveCapacity(pageCount)
        for index in 0..<pageCount {
            let width = index == currentPage ? activeDotWidth : dotWidth
            centers.append(x + width / 2)
            x += width + spacing
        }
        return centers
    }
}

@MainActor
final class LaunchpadSearchFieldState: ObservableObject {
    @Published var layout = LaunchpadSearchFieldLayout()
    @Published var trackpadProgress: CGFloat = 1
    @Published var displayMode: LaunchGlassDisplayMode = LaunchGlassDisplayMode.current
    @Published var folderHeaderTopInset: CGFloat?
    @Published var folderCardWidth: CGFloat = 620
}

/// Pure AppKit + CoreAnimation Tahoe / LaunchOS Liquid Glass floating window chrome
/// rendered behind the Metal content stage in `.floating` display mode.
/// Uses ONE native `NSVisualEffectView(.behindWindow)` + GPU specular rim layers
/// to avoid WindowServer double-blur stalls at 120Hz.
@MainActor
private final class FloatingGlassChromeView: NSView {
    private let effectView = NSVisualEffectView()
    private let tintGradientLayer = CAGradientLayer()
    private let specularRimLayer = CAShapeLayer()
    static let cornerRadius: CGFloat = 34

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.44
        layer?.shadowRadius = 42
        layer?.shadowOffset = CGSize(width: 0, height: -18)

        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = Self.cornerRadius
        effectView.layer?.cornerCurve = .continuous
        effectView.layer?.masksToBounds = true
        addSubview(effectView)

        tintGradientLayer.colors = [
            NSColor.white.withAlphaComponent(0.11).cgColor,
            NSColor.white.withAlphaComponent(0.02).cgColor,
            NSColor.black.withAlphaComponent(0.20).cgColor
        ]
        tintGradientLayer.locations = [0.0, 0.32, 1.0]
        tintGradientLayer.startPoint = CGPoint(x: 0.5, y: 1.0)
        tintGradientLayer.endPoint = CGPoint(x: 0.5, y: 0.0)
        effectView.layer?.addSublayer(tintGradientLayer)

        specularRimLayer.fillColor = NSColor.clear.cgColor
        specularRimLayer.strokeColor = NSColor.white.withAlphaComponent(0.36).cgColor
        specularRimLayer.lineWidth = 1.15
        effectView.layer?.addSublayer(specularRimLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func layout() {
        super.layout()
        if !effectView.frame.equalTo(bounds) {
            effectView.frame = bounds
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintGradientLayer.frame = bounds
        let rounded = CGPath(
            roundedRect: bounds.insetBy(dx: 0.6, dy: 0.6),
            cornerWidth: Self.cornerRadius,
            cornerHeight: Self.cornerRadius,
            transform: nil
        )
        specularRimLayer.frame = bounds
        specularRimLayer.path = rounded
        layer?.shadowPath = CGPath(
            roundedRect: bounds,
            cornerWidth: Self.cornerRadius,
            cornerHeight: Self.cornerRadius,
            transform: nil
        )
        CATransaction.commit()
    }
}

@MainActor
final class LaunchpadContainerView: NSView {
    private let store: AppStore
    private let backgroundView: DesktopBackgroundView
    private let floatingScrimView = NSView()
    private let floatingChromeView: FloatingGlassChromeView
    private let contentStageView: NSView
    private let folderBackdropView: LiquidGlassFolderBackdropView
    private let metalView: LaunchpadMetalView
    private let overlayView: PassthroughHostingView<LaunchpadOverlayView>
    private let searchField: LaunchpadSearchFieldState
    private var organizeView: OrganizeModeView?
    private var activePickerSheet: NSWindow?
    private var lastSyncedFolderCount: Int = -1
    private var cancellables = Set<AnyCancellable>()
    private var trackpadDirection: TrackpadPinchDirection?
    private var targetTrackpadProgress: CGFloat?
    private var isTrackpadContentReady = false
    private var previousTrackpadFrame: CFTimeInterval?
    private struct TrackpadSettlement {
        let from: CGFloat
        let destination: CGFloat
        let start: CFTimeInterval
        let duration: TimeInterval
        let completion: () -> Void
    }
    private var trackpadSettlement: TrackpadSettlement?
    private var trackpadDisplayLink: CADisplayLink?

    var metal: LaunchpadMetalView { metalView }
    var background: DesktopBackgroundView { backgroundView }
    var isOrganizing: Bool { organizeView != nil }
    var displayedTrackpadProgress: CGFloat { searchField.trackpadProgress }

    init(store: AppStore) {
        self.store = store
        let searchField = LaunchpadSearchFieldState()
        self.searchField = searchField
        backgroundView = DesktopBackgroundView(screen: NSScreen.main)
        floatingChromeView = FloatingGlassChromeView(frame: .zero)
        contentStageView = NSView(frame: .zero)
        folderBackdropView = LiquidGlassFolderBackdropView(frame: .zero)
        metalView = LaunchpadMetalView(store: store)
        overlayView = PassthroughHostingView(rootView: LaunchpadOverlayView(store: store, searchField: searchField))
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        contentStageView.wantsLayer = true
        contentStageView.layer?.backgroundColor = NSColor.clear.cgColor

        floatingScrimView.wantsLayer = true
        floatingScrimView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.15).cgColor
        floatingScrimView.alphaValue = 0
        floatingScrimView.isHidden = true

        addSubview(backgroundView)
        addSubview(floatingScrimView)
        addSubview(floatingChromeView)
        addSubview(contentStageView)
        contentStageView.addSubview(folderBackdropView)
        contentStageView.addSubview(metalView)
        contentStageView.addSubview(overlayView)

        overlayView.onSelectPageAt = { [weak self] point in
            guard let self else { return }
            _ = self.store.selectPage(
                at: point,
                in: self.overlayView.bounds,
                scrubbing: true,
                flipped: self.overlayView.isFlipped
            )
        }
        syncPageIndicatorHitState()
        applyDisplayModeChrome(animated: false)

        // Overlay chrome fades with presentation progress.
        overlayView.alphaValue = 0
        floatingChromeView.alphaValue = 0

        store.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                NotificationCenter.default.post(name: .qlaunchpadStoreChanged, object: self)
                self.syncOverlayAlpha()
                self.syncPageIndicatorHitState()
                if let folderID = self.store.openedFolderID {
                    let count = self.store.folder(withID: folderID)?.appIDs.count ?? 0
                    if count != self.lastSyncedFolderCount {
                        self.lastSyncedFolderCount = count
                        self.syncFolderCardBackdrop(animated: true)
                    }
                } else if self.lastSyncedFolderCount != -1 {
                    self.lastSyncedFolderCount = -1
                }
            }
            .store(in: &cancellables)

        // Resign any field editor so SwiftUI can fade search ↔ folder title.
        // Remounting the hosting view would cancel that transition.
        store.$openedFolderID
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] folderID in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
                self.overlayView.isFolderOpen = (folderID != nil)
                self.syncFolderCardBackdrop(animated: true)
            }
            .store(in: &cancellables)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(presentationNote(_:)),
            name: .qlaunchpadPresentationChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(cacheClearRequested),
            name: .qlaunchpadCacheClearRequested,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showOrganizer),
            name: .qlaunchpadOpenOrganizer,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(searchFieldSizeChanged),
            name: .qlaunchpadSearchFieldSizeChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(displayModeChanged),
            name: .qlaunchpadDisplayModeChanged,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(presentNewFolderPicker),
            name: .qlaunchpadCreateNewFolder,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(presentEditFolderPicker(_:)),
            name: .qlaunchpadEditFolderApps,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(gridLayoutDidChange),
            name: .qlaunchpadGridLayoutChanged,
            object: nil
        )
    }

    @objc private func gridLayoutDidChange() {
        syncFolderCardBackdrop(animated: true)
        metalView.needsDisplay = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func presentationNote(_ note: Notification) {
        guard let showing = note.userInfo?["showing"] as? Bool else { return }
        let style = (note.userInfo?["animationStyle"] as? String)
            .flatMap(LaunchpadAnimationStyle.init(rawValue:))
            ?? LaunchpadAnimationStyle.current
        setPresentationScale(1)
        guard style != .none else {
            overlayView.alphaValue = showing ? 1 : 0
            let isFloating = LaunchGlassDisplayMode.current == .floating
            floatingChromeView.alphaValue = (showing && isFloating) ? 1 : 0
            floatingScrimView.alphaValue = (showing && isFloating) ? 1 : 0
            if !showing { backgroundView.alphaValue = 0 }
            return
        }
        // Fade dismissal is performed on the containing NSPanel. Keeping these
        // child layers unchanged avoids multiplying two opacity animations.
        if !showing, style == .fade { return }
        let transitionDuration = showing ? style.duration : style.dismissalDuration
        let overlayDuration = min(transitionDuration, 0.32)
        let isFloating = LaunchGlassDisplayMode.current == .floating
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = overlayDuration
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            overlayView.animator().alphaValue = showing ? 1 : 0
            if isFloating {
                floatingChromeView.animator().alphaValue = showing ? 1 : 0
                floatingScrimView.animator().alphaValue = showing ? 1 : 0
            }
        }
        if !showing {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = style.dismissalDuration
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                backgroundView.animator().alphaValue = 0
                floatingChromeView.animator().alphaValue = 0
                floatingScrimView.animator().alphaValue = 0
            }
        }
    }

    @objc private func cacheClearRequested() {
        backgroundView.clearCacheAndReload()
    }

    @objc private func showOrganizer() {
        guard organizeView == nil, store.allowsUserLayoutEditing,
              store.openedFolderID == nil else { return }
        let view = OrganizeModeView(store: store) { [weak self] in
            self?.hideOrganizer()
        }
        view.frame = bounds
        addSubview(view)
        view.layoutSubtreeIfNeeded()
        organizeView = view
        metalView.alphaValue = 0
        metalView.isHidden = true
        backgroundView.isHidden = true
        floatingScrimView.isHidden = true
        floatingChromeView.isHidden = true
        folderBackdropView.isHidden = true
        overlayView.alphaValue = 0
        overlayView.isHidden = true
        window?.makeFirstResponder(self)
    }

    func hideOrganizer() {
        guard let organizeView else { return }
        organizeView.removeFromSuperview()
        self.organizeView = nil
        metalView.isHidden = false
        let isFloating = LaunchGlassDisplayMode.current == .floating
        backgroundView.isHidden = isFloating
        floatingScrimView.isHidden = !isFloating
        floatingChromeView.isHidden = !isFloating
        overlayView.isHidden = false
        syncFolderCardBackdrop(animated: false)
        if store.isPresented {
            metalView.alphaValue = 1
            overlayView.alphaValue = 1
            floatingChromeView.alphaValue = isFloating ? 1 : 0
            floatingScrimView.alphaValue = isFloating ? 1 : 0
        }
    }

    private func syncOverlayAlpha() {
        guard !isOrganizing, trackpadDirection == nil else { return }
        // Keep overlay in sync if presentationProgress is driven from Metal.
        if store.presentation == .visible {
            overlayView.alphaValue = 1
            if LaunchGlassDisplayMode.current == .floating {
                floatingChromeView.alphaValue = 1
                floatingScrimView.alphaValue = 1
            } else {
                backgroundView.alphaValue = 1
            }
        }
    }

    private func syncPageIndicatorHitState() {
        overlayView.pageCount = store.pageCount
        overlayView.currentPage = store.currentPage
        overlayView.isSearching = store.isSearching
        overlayView.isFolderOpen = (store.openedFolderID != nil)
    }

    private func computeFloatingStageRect(in containerBounds: NSRect) -> NSRect {
        guard containerBounds.width > 400, containerBounds.height > 300 else {
            return containerBounds
        }
        let targetWidth = min(max(containerBounds.width * 0.80, 920), min(containerBounds.width - 72, 1380))
        let targetHeight = min(max(containerBounds.height * 0.76, 620), min(containerBounds.height - 84, 900))
        let x = round((containerBounds.width - targetWidth) * 0.5)
        let y = round((containerBounds.height - targetHeight) * 0.5)
        return NSRect(x: x, y: y, width: targetWidth, height: targetHeight)
    }

    private func stageRect(for mode: LaunchGlassDisplayMode) -> NSRect {
        switch mode {
        case .fullscreen:
            return bounds
        case .floating:
            return computeFloatingStageRect(in: bounds)
        }
    }

    private func applyDisplayModeChrome(animated: Bool) {
        let mode = LaunchGlassDisplayMode.current
        if searchField.displayMode != mode {
            searchField.displayMode = mode
        }
        let isFloating = (mode == .floating)
        backgroundView.isHidden = isFloating || isOrganizing
        floatingScrimView.isHidden = !isFloating || isOrganizing
        floatingChromeView.isHidden = !isFloating || isOrganizing

        let targetFrame = stageRect(for: mode)
        let applyFrames = {
            if !self.floatingScrimView.frame.equalTo(self.bounds) {
                self.floatingScrimView.frame = self.bounds
            }
            if !self.floatingChromeView.frame.equalTo(targetFrame) {
                self.floatingChromeView.frame = targetFrame
            }
            if !self.contentStageView.frame.equalTo(targetFrame) {
                self.contentStageView.frame = targetFrame
            }
            self.contentStageView.layer?.cornerRadius = isFloating ? FloatingGlassChromeView.cornerRadius : 0
            self.contentStageView.layer?.cornerCurve = .continuous
            self.contentStageView.layer?.masksToBounds = isFloating

            let stageBounds = NSRect(origin: .zero, size: targetFrame.size)
            if !self.folderBackdropView.frame.equalTo(stageBounds) {
                self.folderBackdropView.frame = stageBounds
            }
            if !self.metalView.frame.equalTo(stageBounds) {
                self.metalView.frame = stageBounds
            }
            if !self.overlayView.frame.equalTo(stageBounds) {
                self.overlayView.frame = stageBounds
            }
            if let organizeView = self.organizeView, !organizeView.frame.equalTo(self.bounds) {
                organizeView.frame = self.bounds
            }
        }

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                ctx.allowsImplicitAnimation = true
                applyFrames()
                self.floatingChromeView.alphaValue = (isFloating && self.store.isPresented) ? 1 : 0
                self.floatingScrimView.alphaValue = (isFloating && self.store.isPresented) ? 1 : 0
            }
        } else {
            applyFrames()
            floatingChromeView.alphaValue = (isFloating && store.isPresented) ? 1 : 0
            floatingScrimView.alphaValue = (isFloating && store.isPresented) ? 1 : 0
        }

        if let screen = window?.screen ?? NSScreen.main {
            updateSearchFieldLayout(on: screen)
        }
        syncFolderCardBackdrop(animated: false)
        metalView.needsDisplay = true
    }

    @objc private func displayModeChanged() {
        applyDisplayModeChrome(animated: store.isPresented)
    }

    private func syncFolderCardBackdrop(animated: Bool) {
        let isOpen = store.openedFolderID != nil && !store.isSearching && !isOrganizing
        let stageSize = contentStageView.bounds.size
        guard stageSize.width > 100, stageSize.height > 100 else {
            folderBackdropView.setFolderVisible(false, cardRect: .zero, animated: false)
            metalView.activeFolderCardRect = .zero
            return
        }
        let folderItemCount: Int
        if let folderID = store.openedFolderID, let folder = store.folder(withID: folderID) {
            folderItemCount = max(folder.appIDs.count, 1)
        } else {
            folderItemCount = 4
        }
        let cardRect = LiquidGlassFolderBackdropView.computeCardRect(
            in: stageSize,
            searchFieldLayout: searchField.layout,
            itemCount: folderItemCount
        )
        // Float the LaunchOS folder title gracefully ABOVE the compact crystal card.
        let headerTop: CGFloat? = isOpen ? max(22, cardRect.minY - 60) : nil
        overlayView.folderHeaderTopInset = headerTop
        if searchField.folderHeaderTopInset != headerTop {
            searchField.folderHeaderTopInset = headerTop
        }
        if isOpen && abs(searchField.folderCardWidth - cardRect.width) > 0.5 {
            searchField.folderCardWidth = cardRect.width
        }
        metalView.activeFolderCardRect = isOpen ? cardRect : .zero
        folderBackdropView.setFolderVisible(isOpen, cardRect: cardRect, animated: animated)
    }

    @objc private func presentNewFolderPicker() {
        presentFolderPicker(existingFolder: nil)
    }

    @objc private func presentEditFolderPicker(_ note: Notification) {
        let folderID = (note.userInfo?["folderID"] as? String) ?? store.openedFolderID
        guard let folderID, let folder = store.folder(withID: folderID) else { return }
        presentFolderPicker(existingFolder: folder)
    }

    private func presentFolderPicker(existingFolder: AppFolder?) {
        guard activePickerSheet == nil, let parentWindow = window else { return }
        let sheetWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 480),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let rootView = FolderAppPickerSheet(
            store: store,
            existingFolder: existingFolder
        ) { [weak self, weak parentWindow, weak sheetWindow] in
            if let parentWindow, let sheetWindow {
                parentWindow.endSheet(sheetWindow)
            }
            self?.activePickerSheet = nil
            self?.syncFolderCardBackdrop(animated: false)
            self?.metalView.needsDisplay = true
        }
        sheetWindow.contentView = NSHostingView(rootView: rootView)
        activePickerSheet = sheetWindow
        parentWindow.beginSheet(sheetWindow) { [weak self] _ in
            self?.activePickerSheet = nil
        }
    }

    override func mouseDown(with event: NSEvent) {
        // In Tahoe Floating Glass mode, clicking the transparent desktop margin
        // around the floating glass panel closes an open folder or dismisses LaunchGlass.
        if LaunchGlassDisplayMode.current == .floating {
            let point = convert(event.locationInWindow, from: nil)
            if !contentStageView.frame.contains(point) {
                NotificationCenter.default.post(name: .qlaunchpadEscapePressed, object: nil)
                return
            }
        }
        super.mouseDown(with: event)
    }

    override func layout() {
        super.layout()
        if !backgroundView.frame.equalTo(bounds) {
            backgroundView.frame = bounds
        }
        if !floatingScrimView.frame.equalTo(bounds) {
            floatingScrimView.frame = bounds
        }
        let mode = LaunchGlassDisplayMode.current
        let targetFrame = stageRect(for: mode)
        if !floatingChromeView.frame.equalTo(targetFrame) {
            floatingChromeView.frame = targetFrame
        }
        if !contentStageView.frame.equalTo(targetFrame) {
            contentStageView.frame = targetFrame
        }
        let stageBounds = NSRect(origin: .zero, size: targetFrame.size)
        if !folderBackdropView.frame.equalTo(stageBounds) {
            folderBackdropView.frame = stageBounds
        }
        if !metalView.frame.equalTo(stageBounds) {
            metalView.frame = stageBounds
        }
        if !overlayView.frame.equalTo(stageBounds) {
            overlayView.frame = stageBounds
        }
        if let organizeView, !organizeView.frame.equalTo(bounds) {
            organizeView.frame = bounds
        }
        syncFolderCardBackdrop(animated: false)
    }

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool { true }

    override func magnify(with event: NSEvent) {
        if GridLayoutPreset.current.isInfiniteCanvas, !isOrganizing, window?.attachedSheet == nil {
            metalView.magnify(with: event)
        } else {
            super.magnify(with: event)
        }
    }

    override func keyDown(with event: NSEvent) {
        // Esc
        if event.keyCode == 53 {
            if isOrganizing {
                hideOrganizer()
                return
            }
            NotificationCenter.default.post(name: .qlaunchpadEscapePressed, object: nil)
            return
        }
        // Fallback keyboard navigation when the search field is not first responder.
        if event.keyCode == 123 {
            store.moveKeyboardFocus(.left)
            return
        }
        if event.keyCode == 124 {
            store.moveKeyboardFocus(.right)
            return
        }
        if event.keyCode == 125 {
            store.moveKeyboardFocus(.down)
            return
        }
        if event.keyCode == 126 {
            store.moveKeyboardFocus(.up)
            return
        }
        super.keyDown(with: event)
    }

    func prepareForShow(
        on screen: NSScreen,
        animationStyle _: LaunchpadAnimationStyle
    ) {
        applyDisplayModeChrome(animated: false)
        updateSearchFieldLayout(on: screen)
        hideOrganizer()
        setPresentationScale(1)
        // Hide any drawable retained from the previous presentation until Metal
        // confirms that the new animation's transparent start frame is ready.
        metalView.alphaValue = 0
        overlayView.alphaValue = 0
        floatingChromeView.alphaValue = 0
        floatingScrimView.alphaValue = 0
        applyFloatingScale(1.0, animated: false)
        folderBackdropView.setFolderVisible(false, cardRect: .zero, animated: false)
        backgroundView.prepare(for: screen)
        backgroundView.prepareForPresentation()
    }

    @objc private func searchFieldSizeChanged() {
        if let screen = window?.screen ?? NSScreen.main {
            updateSearchFieldLayout(on: screen)
        }
    }

    func updateSearchFieldLayout(on screen: NSScreen) {
        let rawValue = UserDefaults.standard.string(forKey: LaunchpadSearchFieldSize.defaultsKey)
        let isFloating = LaunchGlassDisplayMode.current == .floating
        let stageWidth = contentStageView.bounds.width > 100
            ? contentStageView.bounds.width
            : (isFloating ? computeFloatingStageRect(in: screen.frame).width : screen.frame.width)
        let safeTop: CGFloat = isFloating ? 0 : screen.safeAreaInsets.top
        let layout = LaunchpadSearchFieldLayout(
            preset: rawValue.flatMap(LaunchpadSearchFieldSize.init(rawValue:)) ?? .defaultSize,
            availableWidth: stageWidth,
            displaySafeTop: safeTop
        )
        guard searchField.layout != layout else { return }
        overlayView.searchFieldLayout = layout
        metalView.searchFieldLayout = layout
        metalView.needsDisplay = true
        searchField.layout = layout
        syncFolderCardBackdrop(animated: false)
    }

    func revealPrimedMetalContent() {
        metalView.alphaValue = 1
    }

    func revealPrimedTrackpadContent() {
        isTrackpadContentReady = true
        revealPrimedMetalContent()
    }

    func setTrackpadPresentationProgress(_ progress: CGFloat, direction: TrackpadPinchDirection) {
        if trackpadDirection == nil {
            trackpadDirection = direction
            isTrackpadContentReady = direction == .outward
            if direction == .inward {
                renderTrackpadPresentation(0)
            } else {
                metalView.beginTrackpadDismissal()
            }
        }
        targetTrackpadProgress = progress
        startTrackpadDisplayLink()
    }

    private func renderTrackpadPresentation(_ progress: CGFloat) {
        guard let direction = trackpadDirection else { return }
        if searchField.trackpadProgress != progress {
            searchField.trackpadProgress = progress
        }
        if direction == .outward || metalView.alphaValue > 0 {
            metalView.setTrackpadPresentationProgress(progress, direction: direction)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if direction == .outward {
            // A retained drawable must not leave an icon visible at a held endpoint.
            metalView.alphaValue = progress > 0 ? 1 : 0
        }
        overlayView.alphaValue = progress
        organizeView?.alphaValue = progress
        if LaunchGlassDisplayMode.current == .floating {
            floatingChromeView.alphaValue = progress
            floatingScrimView.alphaValue = progress
        } else {
            backgroundView.setTrackpadPresentationProgress(progress, opening: direction == .inward)
        }
        CATransaction.commit()
    }

    func settleTrackpadPresentation(
        at progress: CGFloat, duration: TimeInterval, completion: @escaping () -> Void
    ) {
        targetTrackpadProgress = nil
        trackpadSettlement = TrackpadSettlement(
            from: searchField.trackpadProgress, destination: progress, start: CACurrentMediaTime(),
            duration: duration, completion: completion
        )
        startTrackpadDisplayLink()
    }

    private func startTrackpadDisplayLink() {
        guard trackpadDisplayLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(advanceTrackpadFrame(_:)))
        trackpadDisplayLink = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func advanceTrackpadFrame(_ link: CADisplayLink) {
        let frameTime = link.targetTimestamp
        let elapsed = frameTime - (previousTrackpadFrame ?? link.timestamp)
        previousTrackpadFrame = frameTime
        guard let settlement = trackpadSettlement else {
            if isTrackpadContentReady, let target = targetTrackpadProgress {
                let progress = trackpadDirection == .inward
                    ? TrackpadPresentationCurve.nextInwardProgress(
                        from: displayedTrackpadProgress, toward: target, elapsed: elapsed
                    )
                    : target
                renderTrackpadPresentation(progress)
                if progress == target { targetTrackpadProgress = nil }
            }
            return
        }
        let t = CGFloat(min(1, max(0, (frameTime - settlement.start) / settlement.duration)))
        let eased = t * t * (3 - 2 * t)
        let progress = settlement.from + (settlement.destination - settlement.from) * eased
        renderTrackpadPresentation(progress)
        if t == 1 {
            trackpadDisplayLink?.invalidate()
            trackpadDisplayLink = nil
            trackpadSettlement = nil
            settlement.completion()
        }
    }

    func endTrackpadPresentation() {
        if trackpadDirection == .outward {
            metalView.endTrackpadDismissal()
        }
        trackpadDisplayLink?.invalidate()
        trackpadDisplayLink = nil
        trackpadSettlement = nil
        targetTrackpadProgress = nil
        isTrackpadContentReady = false
        previousTrackpadFrame = nil
        trackpadDirection = nil
        if searchField.trackpadProgress != 1 { searchField.trackpadProgress = 1 }
        organizeView?.alphaValue = 1
        backgroundView.resetTrackpadBlur()
    }

    func hideImmediately() {
        hideOrganizer()
        [backgroundView, floatingScrimView, floatingChromeView, metalView, overlayView].forEach { view in
            view.layer?.removeAllAnimations()
            view.alphaValue = 0
        }
        applyFloatingScale(1.0, animated: false)
        folderBackdropView.setFolderVisible(false, cardRect: .zero, animated: false)
        endTrackpadPresentation()
        setPresentationScale(1)
    }

    private func setPresentationScale(_ scale: CGFloat) {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
        CATransaction.commit()
    }

    private func applyFloatingScale(_ scale: CGFloat, animated: Bool) {
        let views: [NSView] = [floatingChromeView, contentStageView]
        for view in views {
            guard let layer = view.layer else { continue }
            let b = view.bounds
            guard b.width > 1, b.height > 1 else { continue }
            var transform = CATransform3DIdentity
            transform = CATransform3DTranslate(transform, b.midX, b.midY, 0)
            transform = CATransform3DScale(transform, scale, scale, 1)
            transform = CATransform3DTranslate(transform, -b.midX, -b.midY, 0)
            if animated {
                let anim = CABasicAnimation(keyPath: "transform")
                anim.fromValue = layer.presentation()?.transform ?? layer.transform
                anim.toValue = transform
                anim.duration = 0.28
                anim.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                layer.add(anim, forKey: "floatingGlassScale")
            } else {
                layer.removeAnimation(forKey: "floatingGlassScale")
            }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.transform = transform
            CATransaction.commit()
        }
    }

    func animateWallpaperIn(duration: CFTimeInterval = 0.64) {
        if LaunchGlassDisplayMode.current == .floating {
            applyFloatingScale(0.95, animated: false)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = min(duration, 0.30)
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1.0, 0.36, 1.0)
                floatingChromeView.animator().alphaValue = 1
                floatingScrimView.animator().alphaValue = 1
            }
            applyFloatingScale(1.0, animated: true)
        } else {
            backgroundView.animateWallpaperIn(duration: duration)
        }
    }

    func showWallpaperImmediately() {
        if LaunchGlassDisplayMode.current == .floating {
            applyFloatingScale(1.0, animated: false)
            floatingChromeView.alphaValue = 1
            floatingScrimView.alphaValue = 1
        } else {
            backgroundView.showWallpaperImmediately()
        }
    }
}

// MARK: - SwiftUI overlay

struct LaunchpadOverlayView: View {
    @ObservedObject var store: AppStore
    @ObservedObject var searchField: LaunchpadSearchFieldState
    @ObservedObject private var language = LocalizationManager.shared

    var body: some View {
        GeometryReader { _ in
            ZStack {
                VStack(spacing: 0) {
                    ZStack {
                        if let folderID = store.openedFolderID,
                           let folder = store.folder(withID: folderID) {
                            FolderTitleField(
                                store: store,
                                folder: folder,
                                layout: searchField.layout,
                                cardWidth: searchField.folderCardWidth
                            )
                            .transition(.opacity)
                        } else {
                            SearchField(store: store, searchField: searchField, layout: searchField.layout)
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeOut(duration: 0.40), value: store.openedFolderID)
                    .background {
                        Color.clear
                            .frame(
                                width: searchField.layout.hitSize.width,
                                height: searchField.layout.hitSize.height
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                guard store.openedFolderID == nil else { return }
                                NotificationCenter.default.post(
                                    name: .qlaunchpadFocusSearch,
                                    object: nil
                                )
                            }
                            .accessibilityHidden(true)
                    }
                    .padding(
                        .top,
                        store.openedFolderID != nil
                            ? (searchField.folderHeaderTopInset ?? searchField.layout.topInset)
                            : searchField.layout.topInset
                    )
                    .offset(y: -(1 - searchField.trackpadProgress)
                        * (searchField.layout.topInset + searchField.layout.size.height + 12))
                    Spacer(minLength: 0)
                    PageIndicator(store: store)
                        .padding(.bottom, LaunchpadPageIndicatorHitArea.bottomInset)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if store.isSearching && store.displayItems.isEmpty {
                    SearchEmptyStatePill(query: store.searchText)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                if store.isDraggingFolderApp {
                    FolderRemovalDropZone(isTargeted: store.isFolderRemovalTargeted)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, 76)
                        .transition(.opacity.combined(with: .scale(scale: 0.9)))
                } else if store.isSpringLoadingFolder {
                    DragHintGlassPill(
                        symbol: "folder.fill",
                        text: L10n.tr("launchpad.springLoadingFolder")
                    )
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 76)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                } else if store.isOptionLockDragActive {
                    DragHintGlassPill(
                        symbol: "lock.fill",
                        text: L10n.tr("launchpad.optionLockActive")
                    )
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 76)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: 0.18), value: store.isDraggingFolderApp)
            .animation(.easeOut(duration: 0.14), value: store.isFolderRemovalTargeted)
            .animation(.easeOut(duration: 0.16), value: store.isOptionLockDragActive)
            .animation(.easeOut(duration: 0.16), value: store.isSpringLoadingFolder)
        }
        .ignoresSafeArea()
        .environment(\.locale, language.locale)
    }
}

private struct SearchEmptyStatePill: View {
    let query: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.white.opacity(0.62))
            Text(L10n.tr("launchpad.searchEmpty.title"))
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.92))
            Text(L10n.tr("launchpad.searchEmpty.hint"))
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.58))
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
        .background {
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            if #available(macOS 26.0, *) {
                shape.fill(.clear).glassEffect(.regular, in: shape)
            } else {
                shape.fill(.ultraThinMaterial).overlay(shape.fill(Color.white.opacity(0.06)))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.22), radius: 22, y: 10)
        .allowsHitTesting(false)
    }
}

private struct GlassToolbarIconButton: View {
    let symbol: String
    let size: CGFloat
    let help: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white.opacity(isHovering ? 0.98 : 0.72))
                .symbolRenderingMode(.hierarchical)
                .frame(width: size + 12, height: size + 12)
                .background(
                    Circle()
                        .fill(Color.white.opacity(isHovering ? 0.16 : 0))
                )
                .scaleEffect(isHovering ? 1.04 : 1.0)
                .animation(.easeOut(duration: 0.14), value: isHovering)
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .onHover { isHovering = $0 }
        .help(help)
    }
}

private struct DragHintGlassPill: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
            Text(text)
                .font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.94))
        .padding(.horizontal, 16)
        .frame(height: 38)
        .background {
            let capsule = Capsule(style: .continuous)
            if #available(macOS 26.0, *) {
                capsule
                    .fill(.clear)
                    .glassEffect(.regular, in: capsule)
            } else {
                capsule
                    .fill(.ultraThinMaterial)
                    .overlay(capsule.fill(Color.white.opacity(0.08)))
            }
        }
        .overlay {
            Capsule(style: .continuous)
                .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.22), radius: 14, y: 6)
        .allowsHitTesting(false)
    }
}

private struct FolderRemovalDropZone: View {
    let isTargeted: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 16, weight: .semibold))
            Text(L10n.tr("launchpad.removeFromFolder"))
                .font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(.white.opacity(isTargeted ? 1 : 0.82))
        .frame(width: 240, height: 54)
        .background {
            Capsule(style: .continuous)
                .fill(Color.white.opacity(isTargeted ? 0.20 : 0.09))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(Color.white.opacity(isTargeted ? 0.62 : 0.22), lineWidth: 1)
                }
        }
        .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
        .scaleEffect(isTargeted ? 1.06 : 1)
    }
}

// MARK: - Liquid glass search field

private struct FolderTitleField: View {
    @ObservedObject var store: AppStore
    let folder: AppFolder
    let layout: LaunchpadSearchFieldLayout
    let cardWidth: CGFloat
    @State private var draftName: String
    @State private var isHoveringTitle = false
    @FocusState private var isFocused: Bool

    init(store: AppStore, folder: AppFolder, layout: LaunchpadSearchFieldLayout, cardWidth: CGFloat) {
        self.store = store
        self.folder = folder
        self.layout = layout
        self.cardWidth = cardWidth
        _draftName = State(initialValue: folder.name)
    }

    var body: some View {
        ZStack {
            // Centered LaunchOS-style floating folder title above the crystal card
            TextField(L10n.tr("launchpad.folder"), text: $draftName) {
                commitName()
            }
            .textFieldStyle(.plain)
            .font(.system(size: 26, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.96))
            .shadow(color: .black.opacity(0.28), radius: 8, y: 2)
            .multilineTextAlignment(.center)
            .lineLimit(1)
            .truncationMode(.middle)
            .focused($isFocused)
            .padding(.horizontal, 18)
            .frame(maxWidth: max(220, cardWidth - 180), minHeight: 42, maxHeight: 42)
            .background {
                Capsule(style: .continuous)
                    .fill(Color.white.opacity(isFocused ? 0.16 : (isHoveringTitle ? 0.09 : 0)))
            }
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(isFocused ? 0.42 : (isHoveringTitle ? 0.22 : 0)), lineWidth: 1)
            }
            .onHover { isHoveringTitle = $0 }
            .animation(.easeOut(duration: 0.15), value: isFocused)
            .animation(.easeOut(duration: 0.15), value: isHoveringTitle)

            // Right-aligned compact glass `+` button aligned to the glass card's right edge
            HStack {
                Spacer()
                if store.allowsUserLayoutEditing {
                    GlassToolbarIconButton(
                        symbol: "plus",
                        size: 14,
                        help: L10n.tr("context.manageFolderApps")
                    ) {
                        NotificationCenter.default.post(
                            name: .qlaunchpadEditFolderApps,
                            object: nil,
                            userInfo: ["folderID": folder.id]
                        )
                    }
                    .background {
                        if #available(macOS 26.0, *) {
                            Circle().fill(.clear).glassEffect(.clear.interactive(true), in: Circle())
                        } else {
                            Circle().fill(Color.white.opacity(0.14))
                        }
                    }
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.32), lineWidth: 0.9))
                }
            }
            .padding(.horizontal, 8)
        }
        .frame(width: max(360, cardWidth), height: 46)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.tr("launchpad.folderName"))
        .onAppear {
            draftName = folder.name
        }
        .onChange(of: folder.name) { _, name in
            if !isFocused {
                draftName = name
            }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                commitName()
            }
        }
    }

    private func commitName() {
        store.renameFolder(folder.id, to: draftName)
        if let currentName = store.folder(withID: folder.id)?.name {
            draftName = currentName
        }
    }
}

private struct SearchField: View {
    @ObservedObject var store: AppStore
    @ObservedObject var searchField: LaunchpadSearchFieldState
    let layout: LaunchpadSearchFieldLayout
    @State private var isFocused = false
    /// Bumped to request first-responder; survives overlay reuse across presentations.
    @State private var focusRequestID = 0

    private var scale: CGFloat { layout.fontSize / 16 }

    private var focusedAppWithNameConflict: AppInfo? {
        guard store.isSearching, let focused = store.focusedApp else { return nil }
        let hasConflict = store.displayItems.contains { item in
            guard case .app(let app) = item else { return false }
            return app.id != focused.id && app.name == focused.name
        }
        return hasConflict ? focused : nil
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15 * scale, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .symbolRenderingMode(.hierarchical)

            // AppKit field: custom placeholder color + native IME marked-text handling.
            // SwiftUI `prompt` color is unreliable; overlay placeholders cover preedit.
            AppKitSearchTextField(
                text: Binding(
                    get: { store.searchText },
                    set: { store.updateSearch($0) }
                ),
                isFocused: $isFocused,
                focusRequestID: focusRequestID,
                placeholder: L10n.tr("launchpad.search"),
                fontSize: layout.fontSize
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                DispatchQueue.main.async {
                    focusRequestID &+= 1
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .qlaunchpadFocusSearch)) { _ in
                // Overlay persists between presentations; re-focus on each open.
                focusRequestID &+= 1
            }

            if !store.searchText.isEmpty {
                GlassToolbarIconButton(
                    symbol: "xmark.circle.fill",
                    size: 14 * scale,
                    help: L10n.tr("launchpad.clearSearch")
                ) {
                    store.updateSearch("")
                }
            } else {
                HStack(spacing: 4) {
                    if store.allowsUserLayoutEditing {
                        GlassToolbarIconButton(
                            symbol: "folder.badge.plus",
                            size: 13.5 * scale,
                            help: L10n.tr("launchpad.newFolderHint")
                        ) {
                            NotificationCenter.default.post(name: .qlaunchpadCreateNewFolder, object: nil)
                        }
                    }

                    GlassToolbarIconButton(
                        symbol: searchField.displayMode == .fullscreen
                            ? "macwindow"
                            : "arrow.up.left.and.arrow.down.right",
                        size: 13 * scale,
                        help: L10n.tr(
                            searchField.displayMode == .fullscreen
                                ? "context.switchToFloating"
                                : "context.switchToFullscreen"
                        )
                    ) {
                        LaunchGlassDisplayMode.toggle()
                    }
                }
            }

            GlassToolbarIconButton(
                symbol: "gearshape.fill",
                size: 14 * scale,
                help: L10n.tr("launchpad.openSettings")
            ) {
                NotificationCenter.default.post(name: .qlaunchpadOpenSettings, object: nil)
            }
            .accessibilityLabel(L10n.tr("launchpad.openSettings"))
        }
        .modifier(LaunchpadGlassFieldChrome(size: layout.size, isEmphasized: !store.searchText.isEmpty))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.tr("launchpad.searchApps"))
        .overlay(alignment: .bottom) {
            if let app = focusedAppWithNameConflict {
                let path = (app.resourceSourcePath as NSString).abbreviatingWithTildeInPath
                Label {
                    Text(verbatim: path)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } icon: {
                    Image(systemName: "folder")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 7)
                .frame(height: 16)
                .background(.black.opacity(0.58), in: .capsule)
                .offset(y: 18)
                .allowsHitTesting(false)
                .accessibilityLabel(L10n.tr("launchpad.searchResultLocation", app.name, path))
            }
        }
    }
}

/// Clear liquid glass chip. Rim brightens when typing, not merely because
/// the field holds first-responder (search is auto-focused on open).
private struct LaunchpadGlassFieldChrome: ViewModifier {
    let size: CGSize
    var isEmphasized: Bool
    private var cornerRadius: CGFloat { size.height / 2 }

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .frame(width: size.width, height: size.height)
            .background { glassBackground }
            .overlay { glassStroke }
            .shadow(color: .black.opacity(isEmphasized ? 0.20 : 0.12), radius: isEmphasized ? 18 : 14, y: 6)
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .animation(.easeOut(duration: 0.16), value: isEmphasized)
    }

    @ViewBuilder
    private var glassBackground: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            shape
                .fill(.clear)
                .glassEffect(.clear.interactive(true), in: shape)
        } else if #available(macOS 15.0, *) {
            ZStack {
                shape.fill(.ultraThinMaterial).opacity(0.55)
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.14),
                            Color.white.opacity(0.04),
                            Color.white.opacity(0.02)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                shape.stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.45),
                            Color.white.opacity(0.06),
                            Color.clear
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
            }
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial).opacity(0.5)
                shape.fill(Color.white.opacity(0.05))
            }
        }
    }

    private var glassStroke: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(isEmphasized ? 0.46 : 0.22),
                        Color.white.opacity(0.06)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: isEmphasized ? 1 : 0.8
            )
    }
}

// MARK: - AppKit search field (placeholder color + IME)

/// Native single-line `NSTextView` so the IME field editor can report marked text
/// directly. `NSTextField`'s shared field editor only reliably reports committed
/// text, which is too late for responsive pinyin search.
private struct AppKitSearchTextField: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    var focusRequestID: Int
    var placeholder: String
    var fontSize: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> IMESearchTextView {
        let view = IMESearchTextView(frame: .zero)
        view.setSearchFontSize(fontSize)
        view.setSearchText(text)
        view.placeholder = placeholder
        view.delegate = context.coordinator
        view.onTextChange = { [weak coordinator = context.coordinator] value in
            coordinator?.updateSearchText(value)
        }
        return view
    }

    func updateNSView(_ field: IMESearchTextView, context: Context) {
        context.coordinator.parent = self

        // Never replace the text while IME marked text is active.
        field.setSearchFontSize(fontSize)
        if !field.hasMarkedText(), field.string != text {
            field.setSearchText(text)
        }
        field.placeholder = placeholder
        field.needsDisplay = true

        if focusRequestID != context.coordinator.lastFocusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            DispatchQueue.main.async {
                guard field.superview != nil, let window = field.window else { return }
                if window.firstResponder !== field {
                    window.makeFirstResponder(field)
                }
                field.setSelectedRange(NSRange(location: field.string.utf16.count, length: 0))
                context.coordinator.parent.isFocused = true
            }
        }
    }

    static func dismantleNSView(_ view: IMESearchTextView, coordinator: Coordinator) {
        if view.window?.firstResponder === view {
            view.window?.makeFirstResponder(nil)
        }
        view.removeFromSuperview()
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: AppKitSearchTextField
        var lastFocusRequestID = -1

        init(_ parent: AppKitSearchTextField) {
            self.parent = parent
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.isFocused = true
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.isFocused = false
        }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            updateSearchText(editor.string)
        }

        fileprivate func updateSearchText(_ value: String) {
            if parent.text != value {
                parent.text = value
            }
        }
    }
}

private final class IMESearchTextView: NSTextView {
    var placeholder = "Search"
    var onTextChange: ((String) -> Void)?

    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureAppearance()
    }

    override init(frame frameRect: NSRect) {
        // Let AppKit create and connect the text storage, layout manager, and
        // container. A hand-built TextKit 1 stack can leave a lazy attribute
        // run in an invalid state on newer AppKit versions.
        super.init(frame: frameRect)
        configureAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureAppearance() {
        isRichText = false
        isEditable = true
        isSelectable = true
        drawsBackground = false
        isHorizontallyResizable = false
        isVerticallyResizable = false
        maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        minSize = .zero
        textContainer?.lineFragmentPadding = 0
        textContainer?.widthTracksTextView = true
        textContainerInset = .zero
        font = NSFont.systemFont(ofSize: 16, weight: .medium)
        textColor = NSColor.white.withAlphaComponent(0.95)
        insertionPointColor = .white
        backgroundColor = .clear
        allowsUndo = true
        typingAttributes = [
            .font: font as Any,
            .foregroundColor: textColor as Any
        ]
    }

    func setSearchText(_ value: String) {
        guard !hasMarkedText() else { return }
        guard string != value else { return }

        // Replace the whole value with one fully attributed string. This keeps
        // externally synchronized values valid before AppKit lays them out,
        // without changing the storage during a draw pass.
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font as Any,
            .foregroundColor: textColor as Any
        ]
        textStorage?.setAttributedString(
            NSAttributedString(string: value, attributes: attributes)
        )
        typingAttributes = attributes
    }

    func setSearchFontSize(_ size: CGFloat) {
        guard !hasMarkedText(), font?.pointSize != size else { return }
        let newFont = NSFont.systemFont(ofSize: size, weight: .medium)
        font = newFont
        typingAttributes[.font] = newFont
        needsLayout = true
    }

    override func layout() {
        super.layout()
        // NSTextView defaults to a top-aligned text container. Center the
        // single-line editor in the glass search field so the glyphs and
        // insertion caret align with the surrounding toolbar buttons.
        let lineHeight = max(font?.boundingRectForFont.height ?? 19, 1)
        textContainerInset = NSSize(
            width: 0,
            height: max(0, (bounds.height - lineHeight) * 0.5)
        )
    }

    override func insertText(_ insertString: Any, replacementRange: NSRange) {
        super.insertText(insertString, replacementRange: replacementRange)
        onTextChange?(string)
        needsDisplay = true
    }

    override func setMarkedText(
        _ markedText: Any,
        selectedRange: NSRange,
        replacementRange: NSRange
    ) {
        super.setMarkedText(
            markedText,
            selectedRange: selectedRange,
            replacementRange: replacementRange
        )
        // NSTextView may not send textDidChange while composition is active.
        // Report the value only after AppKit has finished mutating its storage.
        onTextChange?(string)
        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        // Keep single-line container width in sync with the view.
        if let textContainer, textContainer.containerSize.width != newSize.width {
            textContainer.containerSize = NSSize(
                width: max(newSize.width, 1),
                height: textContainer.containerSize.height
            )
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !hasMarkedText() else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font ?? NSFont.systemFont(ofSize: 16, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.55)
        ]
        let size = placeholder.size(withAttributes: attributes)
        let y = max(0, (bounds.height - size.height) / 2)
        placeholder.draw(at: NSPoint(x: 0, y: y), withAttributes: attributes)
    }
}

// MARK: - Page indicator

private struct PageIndicator: View {
    @ObservedObject var store: AppStore

    var body: some View {
        let pageCount = store.pageCount
        let currentPage = store.currentPage
        // Hide when searching or single page.
        if pageCount > 1 && !store.isSearching {
            HStack(spacing: LaunchpadPageIndicatorHitArea.spacing) {
                ForEach(0..<pageCount, id: \.self) { page in
                    Capsule(style: .continuous)
                        .fill(page == currentPage ? Color.white : Color.white.opacity(0.32))
                        .frame(
                            width: page == currentPage
                                ? LaunchpadPageIndicatorHitArea.activeDotWidth
                                : LaunchpadPageIndicatorHitArea.dotWidth,
                            height: LaunchpadPageIndicatorHitArea.dotHeight
                        )
                        .accessibilityLabel(L10n.tr("launchpad.page", page + 1))
                        .accessibilityAddTraits(page == currentPage ? .isSelected : [])
                        .accessibilityAction {
                            store.goToPage(page)
                        }
                }
            }
            .allowsHitTesting(false)
            .padding(.horizontal, LaunchpadPageIndicatorHitArea.horizontalPadding)
            .padding(.vertical, LaunchpadPageIndicatorHitArea.verticalPadding)
            .background {
                if #available(macOS 26.0, *) {
                    Capsule(style: .continuous)
                        .fill(.clear)
                        .glassEffect(.clear, in: Capsule(style: .continuous))
                        .opacity(0.58)
                } else {
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                        .opacity(0.3)
                        .overlay(Capsule(style: .continuous).fill(Color.white.opacity(0.02)))
                }
            }
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .contentShape(Capsule(style: .continuous))
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: currentPage)
            .transition(.opacity.combined(with: .scale(scale: 0.92)))
        }
    }
}
