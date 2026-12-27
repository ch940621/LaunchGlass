import CoreGraphics
import Foundation
import QLaunchpadCore

/// Layout metrics for a Launchpad-style icon grid.
/// Icon texture pixel size normally follows the selected render quality. Compact
/// 64pt layouts always bake at 128px so their textures stay at the intended 2× size.
enum GridLayoutPreset: String, CaseIterable, Identifiable {
    case fourByTwo = "4x2-256"
    case fiveByFour = "5x4-128"
    case sixByFour = "6x4-128"
    case sevenByFive = "7x5-128"
    case infiniteCanvas = "infinite-canvas-128"
    case infiniteCanvas256 = "infinite-canvas-256"
    case sevenByFiveCompact = "7x5-64"
    case eightBySevenCompact = "8x7-64"

    static let defaultsKey = LaunchpadPersistence.gridLayoutPresetKey
    static let defaultPreset: Self = .sixByFour
    static let canvasArrangementKey = "canvasArrangement"
    static let canvasHoverMagnificationKey = "canvasHoverMagnification"
    static let defaultCanvasHoverMagnification = true

    static var canvasHoverMagnificationEnabled: Bool {
        UserDefaults.standard.object(forKey: canvasHoverMagnificationKey) as? Bool
            ?? defaultCanvasHoverMagnification
    }

    static var canvasArrangement: InfiniteCanvasMetrics.Arrangement {
        UserDefaults.standard.string(forKey: canvasArrangementKey)
            .flatMap(InfiniteCanvasMetrics.Arrangement.init(rawValue:)) ?? .grid
    }
    static let menuGroups: [[Self]] = [
        [.fourByTwo, .infiniteCanvas256],
        [.fiveByFour, .sixByFour, .sevenByFive, .infiniteCanvas],
        [.sevenByFiveCompact, .eightBySevenCompact],
    ]

    var id: Self { self }

    var columns: Int {
        switch self {
        case .fourByTwo: 4
        case .fiveByFour: 5
        case .sixByFour: 6
        case .sevenByFive, .sevenByFiveCompact: 7
        case .eightBySevenCompact: 8
        case .infiniteCanvas, .infiniteCanvas256: InfiniteCanvasMetrics.maximumColumns
        }
    }

    var rows: Int {
        switch self {
        case .fourByTwo: 2
        case .fiveByFour, .sixByFour: 4
        case .sevenByFive, .sevenByFiveCompact: 5
        case .eightBySevenCompact: 7
        case .infiniteCanvas, .infiniteCanvas256: 1
        }
    }

    var title: String {
        switch self {
        case .fourByTwo: "4 × 2 (256pt)"
        case .fiveByFour: "5 × 4 (128pt)"
        case .sixByFour: "6 × 4 (128pt)"
        case .sevenByFive: "7 × 5 (128pt)"
        case .infiniteCanvas: L10n.tr("grid.infiniteCanvas.128")
        case .infiniteCanvas256: L10n.tr("grid.infiniteCanvas.256")
        case .sevenByFiveCompact: "7 × 5 (64pt)"
        case .eightBySevenCompact: "8 × 7 (64pt)"
        }
    }

    static var current: Self {
        guard let rawValue = UserDefaults.standard.string(forKey: defaultsKey),
              let preset = Self(rawValue: rawValue) else {
            return defaultPreset
        }
        return preset
    }

    var iconPointSize: CGFloat {
        switch self {
        case .fourByTwo, .infiniteCanvas256: 256
        case .fiveByFour, .sixByFour, .sevenByFive, .infiniteCanvas: 128
        case .sevenByFiveCompact, .eightBySevenCompact: 64
        }
    }

    /// Compact layouts tighten the clear space between neighboring icons.
    var spacingScale: CGFloat {
        switch self {
        case .sevenByFiveCompact: 0.6
        case .eightBySevenCompact: 0.7
        case .fourByTwo, .fiveByFour, .sixByFour, .sevenByFive,
             .infiniteCanvas, .infiniteCanvas256: 1
        }
    }

    /// Texture edge length used to rasterize icons for this layout.
    func iconPixelSize(for quality: IconRenderQuality) -> Int {
        switch self {
        case .sevenByFiveCompact, .eightBySevenCompact:
            128
        case .fourByTwo, .fiveByFour, .sixByFour, .sevenByFive,
             .infiniteCanvas, .infiniteCanvas256:
            Int(iconPointSize * quality.rasterScale)
        }
    }

    var isInfiniteCanvas: Bool {
        switch self {
        case .infiniteCanvas, .infiniteCanvas256: true
        case .fourByTwo, .fiveByFour, .sixByFour, .sevenByFive,
             .sevenByFiveCompact, .eightBySevenCompact: false
        }
    }

    /// Row count written to layout snapshots. Paged grids use their fixed
    /// geometry; an infinite canvas grows vertically to contain every root item.
    func exportedRows(itemCount: Int) -> Int {
        guard isInfiniteCanvas else { return rows }
        return max(
            1,
            Int(ceil(Double(max(itemCount, 1)) / Double(columns)))
        )
    }

    /// Infinite canvases share a 128pt world grid and differ only in zoom ceiling.
    var infiniteCanvasMaximumScale: CGFloat {
        isInfiniteCanvas ? iconPointSize / 128 : 1
    }

    /// Sprite size before the infinite-canvas transform is applied.
    var layoutIconPointSize: CGFloat {
        isInfiniteCanvas ? 128 : iconPointSize
    }
}

/// User-selectable opened-folder card proportion & grid density.
enum FolderLayoutStyle: String, CaseIterable, Identifiable {
    case classic
    case compact
    case spacious

    static let defaultsKey = "launchGlassFolderLayoutStyle"
    static let defaultStyle: Self = .classic

    var id: Self { self }

    var columns: Int {
        switch self {
        case .classic: 5
        case .compact: 4
        case .spacious: 6
        }
    }

    var rows: Int {
        switch self {
        case .classic: 3
        case .compact: 3
        case .spacious: 4
        }
    }

    var pageCapacity: Int { columns * rows }

    var title: String {
        L10n.tr("folderStyle.\(rawValue).title")
    }

    var detail: String {
        L10n.tr("folderStyle.\(rawValue).detail")
    }

    var matrixLabel: String {
        "\(columns) × \(rows)"
    }

    static var current: Self {
        get {
            guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
                  let style = Self(rawValue: raw) else {
                return defaultStyle
            }
            return style
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
            NotificationCenter.default.post(name: .qlaunchpadGridLayoutChanged, object: nil)
        }
    }
}

/// Global icon visual scale multiplier (80% – 115%) applied across both root
/// desktop and opened folders while keeping Metal Display P3 4× supersampling.
enum IconScalePreferences {
    static let defaultsKey = "launchGlassIconScale"
    static let defaultScale: Double = 1.0
    static let minimumScale: Double = 0.80
    static let maximumScale: Double = 1.15

    static var scale: CGFloat {
        let raw = UserDefaults.standard.object(forKey: defaultsKey) as? Double ?? defaultScale
        return CGFloat(min(max(raw, minimumScale), maximumScale))
    }
}

struct GridMetrics {
    static var columns: Int { current.columns }
    static var rows: Int { current.rows }
    static var pageCapacity: Int { columns * rows }

    /// Active folder grid metrics derived from the user's selected `FolderLayoutStyle`.
    static var folderColumns: Int { FolderLayoutStyle.current.columns }
    static var folderRows: Int { FolderLayoutStyle.current.rows }
    static var folderPageCapacity: Int { FolderLayoutStyle.current.pageCapacity }

    private static var current: GridLayoutPreset { GridLayoutPreset.current }

    /// Display size of each app icon in points.
    static var iconPointSize: CGFloat { current.layoutIconPointSize }

    let size: CGSize
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    let gridWidth: CGFloat
    let gridHeight: CGFloat
    let gridLeft: CGFloat
    let gridTop: CGFloat
    let iconSize: CGFloat
    let columnCount: Int
    let rowCount: Int
    /// Non-empty for compact folder layouts; describes the enclosing Liquid Glass card in top-left coords.
    let cardRect: CGRect
    var itemsPerPage: Int { columnCount * rowCount }

    init(size: CGSize, minimumGridTop: CGFloat) {
        self.size = size
        let preset = Self.current
        columnCount = preset.columns
        rowCount = preset.rows
        let scaleFactor = preset.isInfiniteCanvas ? 1.0 : IconScalePreferences.scale
        let requestedIconSize = preset.layoutIconPointSize * scaleFactor
        let vertical = Self.verticalPlacement(
            screenHeight: size.height, iconSize: requestedIconSize, minimumGridTop: minimumGridTop
        )
        let availableHeight = max(size.height - vertical.insetTop - vertical.insetBottom, 1)
        let idealRow = availableHeight / CGFloat(rowCount)
        let extraLabelHeight = AppLabelSize.current.pointSize - AppLabelSize.defaultSize.pointSize
        let labelGap = min(26, vertical.minCellExtra * preset.spacingScale) + extraLabelHeight

        // Horizontal: adaptive margin so Floating Liquid Glass windows (~920-1300pt)
        // stay spacious and balanced instead of cramping icons with full-screen insets.
        let hInset: CGFloat = size.width < 1380 ? min(56, max(28, size.width * 0.042)) : 80
        let availableWidth = max(size.width - hInset * 2, 1)
        let minGap: CGFloat = 24
        let idealCell = availableWidth / CGFloat(columnCount)
        let maxFitIconWidth = max(40, idealCell - minGap)
        let maxFitIconHeight = max(40, idealRow - labelGap)
        let fittedIcon = min(requestedIconSize, maxFitIconWidth)
        iconSize = vertical.centerInChromeBand && !preset.isInfiniteCanvas
            ? min(fittedIcon, maxFitIconHeight)
            : fittedIcon

        let maxCellWidth = max(220, iconSize + minGap)
        let unscaledCellWidth = min(max(idealCell, iconSize + minGap), maxCellWidth)
        cellWidth = iconSize
            + (unscaledCellWidth - iconSize) * preset.spacingScale

        let unscaledCellHeight = min(
            max(idealRow, iconSize + vertical.minCellExtra + extraLabelHeight),
            vertical.maxCell
        )
        let preferredCellHeight = iconSize
            + (unscaledCellHeight - iconSize) * preset.spacingScale
        cellHeight = vertical.centerInChromeBand
            ? max(iconSize, min(preferredCellHeight, idealRow))
            : preferredCellHeight

        gridWidth = cellWidth * CGFloat(columnCount)
        gridHeight = cellHeight * CGFloat(rowCount)
        gridLeft = (size.width - gridWidth) / 2
        if vertical.centerInChromeBand {
            gridTop = Self.centeredGridTop(
                screenHeight: size.height,
                gridHeight: gridHeight,
                cellHeight: cellHeight,
                iconSize: iconSize,
                placement: vertical
            )
        } else {
            // Prefer optical center slightly above geometric center (search field above).
            gridTop = max(vertical.insetTop, (size.height - gridHeight) / 2 - vertical.opticalLift)
        }
        cardRect = .zero
    }

    private init(
        size: CGSize,
        cellWidth: CGFloat,
        cellHeight: CGFloat,
        gridWidth: CGFloat,
        gridHeight: CGFloat,
        gridLeft: CGFloat,
        gridTop: CGFloat,
        iconSize: CGFloat,
        columnCount: Int,
        rowCount: Int,
        cardRect: CGRect
    ) {
        self.size = size
        self.cellWidth = cellWidth
        self.cellHeight = cellHeight
        self.gridWidth = gridWidth
        self.gridHeight = gridHeight
        self.gridLeft = gridLeft
        self.gridTop = gridTop
        self.iconSize = iconSize
        self.columnCount = columnCount
        self.rowCount = rowCount
        self.cardRect = cardRect
    }

    /// Apple Launchpad / LaunchOS-grade opened folder grid driven by the user's
    /// chosen `FolderLayoutStyle` (Classic 5×3, Compact 4×3, or Spacious 6×4)
    /// and global `IconScalePreferences`, with generous breathing room on all sides.
    static func folder(
        size: CGSize,
        minimumGridTop: CGFloat,
        itemCount: Int
    ) -> GridMetrics {
        let style = FolderLayoutStyle.current
        let cols = style.columns
        let rows = style.rows
        let safeCount = max(1, itemCount)
        let actualRows = max(1, min(rows, Int(ceil(Double(safeCount) / Double(cols)))))
        // Preserve a graceful minimum card proportion (2 rows for Classic/Spacious,
        // or generous single-row height for Compact) so folders with few apps never
        // flatten into a cramped narrow strip.
        let layoutRows: Int
        switch style {
        case .classic, .spacious:
            layoutRows = max(2, actualRows)
        case .compact:
            layoutRows = actualRows
        }

        let widthFraction: CGFloat
        let minWidth: CGFloat
        let maxWidth: CGFloat
        let padX: CGFloat
        let padTop: CGFloat
        let padBottom: CGFloat
        let verticalBreathing: CGFloat
        switch style {
        case .classic:
            widthFraction = 0.66
            minWidth = 720
            maxWidth = 1040
            padX = 48
            padTop = 44
            padBottom = 38
            verticalBreathing = 74
        case .compact:
            widthFraction = 0.54
            minWidth = 620
            maxWidth = 780
            padX = 40
            padTop = 38
            padBottom = 34
            verticalBreathing = 68
        case .spacious:
            widthFraction = 0.78
            minWidth = 840
            maxWidth = 1200
            padX = 46
            padTop = 40
            padBottom = 36
            verticalBreathing = 66
        }

        let targetCardWidth = min(
            max(minWidth, size.width * widthFraction),
            max(360, min(size.width - 72, maxWidth))
        )
        let effectivePadX = min(padX, max(24, floor(targetCardWidth * 0.06)))
        let usableWidth = max(260, targetCardWidth - effectivePadX * 2)
        let cellW = floor(usableWidth / CGFloat(cols))

        // Match ~88% of the desktop icon size scaled by the user's Icon Scale slider,
        // while respecting the golden 50%–58% optical fill ratio inside each cell.
        let scaleFactor = IconScalePreferences.scale
        let desiredIcon = current.layoutIconPointSize * 0.88 * scaleFactor
        let opticalMaxIcon = min(124, max(54, cellW * 0.58))
        let baseIcon = min(desiredIcon, opticalMaxIcon)
        let extraLabel = max(0, AppLabelSize.current.pointSize - AppLabelSize.defaultSize.pointSize)

        let headerClearance = max(100, minimumGridTop + 20)
        let bottomClearance: CGFloat = 68
        let maxCardHeight = max(260, size.height - headerClearance - bottomClearance)

        let preferredCellH = baseIcon + verticalBreathing + extraLabel
        let maxCellH = floor((maxCardHeight - padTop - padBottom) / CGFloat(layoutRows))
        let cellH = max(baseIcon + 44, min(preferredCellH, maxCellH))
        let iconSz = min(baseIcon, max(48, cellH - 46 - extraLabel))

        let gridW = cellW * CGFloat(cols)
        let visibleGridH = cellH * CGFloat(layoutRows)
        let fullGridH = cellH * CGFloat(rows)

        let minCardHeight: CGFloat = (style == .compact && layoutRows == 1) ? 276 : 0
        let cardW = round(gridW + effectivePadX * 2)
        let cardH = round(min(maxCardHeight, max(minCardHeight, visibleGridH + padTop + padBottom)))
        let cardLeft = round((size.width - cardW) * 0.5)
        let idealCardTop = (size.height - cardH) * 0.5 + 22
        let cardTop = round(
            min(
                max(headerClearance, idealCardTop),
                max(headerClearance, size.height - cardH - bottomClearance)
            )
        )

        // If `cardH` was expanded by `minCardHeight` (e.g. 1 row in Compact), vertically center the row cleanly.
        let extraVerticalSlack = max(0, cardH - (visibleGridH + padTop + padBottom))
        let gridLeft = round(cardLeft + effectivePadX)
        let gridTop = round(cardTop + padTop + extraVerticalSlack * 0.5)
        let cardRect = CGRect(x: cardLeft, y: cardTop, width: cardW, height: cardH)

        return GridMetrics(
            size: size,
            cellWidth: cellW,
            cellHeight: cellH,
            gridWidth: gridW,
            gridHeight: fullGridH,
            gridLeft: gridLeft,
            gridTop: gridTop,
            iconSize: iconSz,
            columnCount: cols,
            rowCount: rows,
            cardRect: cardRect
        )
    }

    /// Comfortable padding on large displays. 7×5 128pt on a 13" built-in
    /// (~1440×900 / 1470×956) cannot keep that padding and still sit in the
    /// band between the search field and the page dots.
    private struct VerticalPlacement {
        var insetTop: CGFloat
        var insetBottom: CGFloat
        var minCellExtra: CGFloat
        var maxCell: CGFloat
        var opticalLift: CGFloat
        var centerInChromeBand: Bool
    }

    private static func verticalPlacement(
        screenHeight: CGFloat,
        iconSize: CGFloat,
        minimumGridTop: CGFloat
    ) -> VerticalPlacement {
        let comfortable = VerticalPlacement(
            insetTop: max(120, minimumGridTop),
            insetBottom: 96,
            minCellExtra: 48,
            maxCell: max(220, iconSize + 48),
            opticalLift: 12,
            centerInChromeBand: false
        )
        let comfortableBlock = (iconSize + comfortable.minCellExtra * current.spacingScale) * CGFloat(rows)
            + comfortable.insetTop
            + comfortable.insetBottom
        guard screenHeight + 0.5 < comfortableBlock else { return comfortable }

        let chromeBottom = LaunchpadPageIndicatorHitArea.bottomInset
            + LaunchpadPageIndicatorHitArea.dotHeight
            + LaunchpadPageIndicatorHitArea.verticalPadding * 2
        return VerticalPlacement(
            insetTop: minimumGridTop,
            insetBottom: chromeBottom,
            minCellExtra: 40,
            maxCell: comfortable.maxCell,
            opticalLift: 8,
            centerInChromeBand: true
        )
    }

    /// Center the grid, then lift it slightly for the search field. If the
    /// block is taller than the chrome-safe band, pin under the search field
    /// instead of the old 120pt floor (which left 7×5 sitting too low).
    private static func centeredGridTop(
        screenHeight: CGFloat,
        gridHeight: CGFloat,
        cellHeight: CGFloat,
        iconSize: CGFloat,
        placement: VerticalPlacement
    ) -> CGFloat {
        let opticalTop = (screenHeight - gridHeight) / 2 - placement.opticalLift
        let minTop = placement.insetTop - cellHeight * 0.5 + iconSize * 0.5
        let maxTop = screenHeight - placement.insetBottom - gridHeight
        if maxTop + 0.5 < minTop {
            return minTop
        }
        return min(max(opticalTop, minTop), maxTop)
    }

    /// Icon center in **top-left** coordinates (y grows downward). Used by Metal.
    func iconCenter(localIndex: Int, page: Int, pageOffset: Double) -> CGPoint {
        iconCenter(integerLocalIndex: max(localIndex, 0), page: page, pageOffset: pageOffset)
    }

    /// Icon center for a fractional local index. Interpolating the cell center
    /// instead of rounding the index keeps reorder animations smooth across
    /// columns and rows.
    func iconCenter(localIndex: Double, page: Int, pageOffset: Double) -> CGPoint {
        let lowerIndex = max(0, Int(floor(localIndex)))
        let upperIndex = min(itemsPerPage - 1, Int(ceil(localIndex)))
        let fraction = CGFloat(localIndex - floor(localIndex))
        let lower = iconCenter(integerLocalIndex: lowerIndex, page: page, pageOffset: pageOffset)
        let upper = iconCenter(integerLocalIndex: upperIndex, page: page, pageOffset: pageOffset)
        return CGPoint(
            x: lower.x + (upper.x - lower.x) * fraction,
            y: lower.y + (upper.y - lower.y) * fraction
        )
    }

    /// Icon center for a fractional position in the complete app catalog.
    /// This allows an item crossing a page boundary to travel continuously.
    func iconCenter(globalIndex: Double, pageOffset: Double) -> CGPoint {
        let lowerIndex = max(0, Int(floor(globalIndex)))
        let upperIndex = max(lowerIndex, Int(ceil(globalIndex)))
        let fraction = CGFloat(globalIndex - floor(globalIndex))
        let lower = iconCenter(
            localIndex: lowerIndex % itemsPerPage,
            page: lowerIndex / itemsPerPage,
            pageOffset: pageOffset
        )
        let upper = iconCenter(
            localIndex: upperIndex % itemsPerPage,
            page: upperIndex / itemsPerPage,
            pageOffset: pageOffset
        )
        return CGPoint(
            x: lower.x + (upper.x - lower.x) * fraction,
            y: lower.y + (upper.y - lower.y) * fraction
        )
    }

    private func iconCenter(integerLocalIndex: Int, page: Int, pageOffset: Double) -> CGPoint {
        let column = integerLocalIndex % columnCount
        let row = integerLocalIndex / columnCount
        let pageShift = CGFloat(Double(page) - pageOffset) * size.width
        return CGPoint(
            x: gridLeft + cellWidth * (CGFloat(column) + 0.5) + pageShift,
            y: gridTop + cellHeight * (CGFloat(row) + 0.5)
        )
    }

    func labelCenter(localIndex: Int, page: Int, pageOffset: Double) -> CGPoint {
        let center = iconCenter(localIndex: localIndex, page: page, pageOffset: pageOffset)
        return CGPoint(x: center.x, y: center.y + iconSize * 0.5 + 16)
    }

    /// Hit-test using AppKit bottom-left point converted to top-left space.
    func hitTest(
        point: CGPoint,
        pageOffset: Double,
        hitRadiusScale: CGFloat = 0.62
    ) -> (page: Int, localIndex: Int)? {
        let topPoint = CGPoint(x: point.x, y: size.height - point.y)

        // Find nearest page whose grid could contain this x.
        let relative = (topPoint.x - gridLeft) / max(size.width, 1) + pageOffset
        let page = Int(floor(relative + 1e-6))
        guard page >= 0 else { return nil }

        let pageShift = CGFloat(Double(page) - pageOffset) * size.width
        let localX = topPoint.x - gridLeft - pageShift
        let localY = topPoint.y - gridTop
        let column = Int(floor(localX / cellWidth))
        let row = Int(floor(localY / cellHeight))
        guard row >= 0, row < rowCount, column >= 0, column < columnCount else { return nil }

        // Require hit near the icon (not the entire cell).
        let iconCx = cellWidth * (CGFloat(column) + 0.5)
        let iconCy = cellHeight * (CGFloat(row) + 0.5)
        let dx = localX - iconCx
        let dy = localY - iconCy
        let hitRadius = iconSize * hitRadiusScale
        guard (dx * dx + dy * dy) <= hitRadius * hitRadius else { return nil }
        return (page, row * columnCount + column)
    }
}
