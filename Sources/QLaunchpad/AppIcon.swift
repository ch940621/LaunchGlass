import AppKit

enum QLaunchpadResources {
    private static let bundleNames = [
        "LaunchGlass_QLaunchpad.bundle",
        "QLaunchpad_QLaunchpad.bundle",
    ]

    /// Resolve resources without using SwiftPM's generated `Bundle.module`
    /// accessor. Packaged builds put the bundle in `Contents/Resources`.
    static let bundle: Bundle? = {
        let baseDirs = [
            Bundle.main.resourceURL,
            Bundle.main.executableURL?.deletingLastPathComponent(),
            Bundle.main.bundleURL,
        ].compactMap { $0 }

        for dir in baseDirs {
            for name in bundleNames {
                let candidate = dir.appendingPathComponent(name)
                if let bundle = Bundle(url: candidate) {
                    return bundle
                }
            }
        }
        return nil
    }()
}

enum QLaunchpadAppIcon {
    /// Full-color app icon (About / `swift run`). Packaged Dock icons come from Assets.car.
    static var image: NSImage? {
        image(named: "QLaunchpadAppIcon")
    }

    /// Menu bar status item icon (`icons/qlaunch-menubar.png`).
    /// Template so light/dark menu bars tint correctly.
    static var menuBarImage: NSImage? {
        guard let image = image(named: "qlaunch-menubar") else { return nil }
        // 64px source → 18pt display (≈@3.5x; AppKit scales cleanly).
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }

    /// Bundle resource PNG (About social icons, author logo, …).
    static func resourceImage(
        named name: String,
        template: Bool = false,
        pointSize: CGFloat? = nil
    ) -> NSImage? {
        guard let image = image(named: name) else { return nil }
        if let pointSize {
            image.size = NSSize(width: pointSize, height: pointSize)
        }
        image.isTemplate = template
        return image
    }

    private static func image(named name: String) -> NSImage? {
        guard let bundle = QLaunchpadResources.bundle,
              let url = bundle.url(forResource: name, withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}
