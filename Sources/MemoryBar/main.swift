import AppKit
import Foundation

private let bytesPerGiB: UInt64 = 1_073_741_824
private let bytesPerMiB: UInt64 = 1_048_576
private let minimumSwapGrowthBytes: UInt64 = 4 * bytesPerMiB
private let criticalSwapSampleCount = 3
private let languageDefaultsKey = "MemoryCapsuleLanguage"

private enum AppLanguage: String {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
}

private struct MemorySnapshot {
    let total: UInt64
    let used: UInt64
    let available: UInt64
    let free: UInt64
    let active: UInt64
    let inactive: UInt64
    let wired: UInt64
    let compressed: UInt64
    let swapUsed: UInt64
    let swapTotal: UInt64
    let pageOutBytes: UInt64
    let swapOutBytes: UInt64

    var usedPercent: Double {
        guard total > 0 else { return 0 }
        return (Double(used) / Double(total)) * 100
    }
}

private enum MemoryLevel: Int {
    case normal
    case warning
    case critical
}

private struct SwapActivity {
    static let idle = SwapActivity(pageOutBytes: 0, swapOutBytes: 0, swapUsedGrowthBytes: 0)

    let pageOutBytes: UInt64
    let swapOutBytes: UInt64
    let swapUsedGrowthBytes: UInt64

    var writeBytes: UInt64 {
        max(max(pageOutBytes, swapOutBytes), swapUsedGrowthBytes)
    }

    var isActive: Bool {
        pageOutBytes > 0 || swapOutBytes > 0 || swapUsedGrowthBytes >= minimumSwapGrowthBytes
    }
}

private struct MemoryAssessment {
    let level: MemoryLevel
    let swapActivity: SwapActivity
    let consecutiveSwapActivitySamples: Int
    let criticalSwapUsedThreshold: UInt64
}

private final class MemorySampler {
    private let pageSize: UInt64

    init() {
        var size: vm_size_t = 0
        host_page_size(mach_host_self(), &size)
        self.pageSize = UInt64(size)
    }

    func snapshot() -> MemorySnapshot? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else { return nil }

        let total = ProcessInfo.processInfo.physicalMemory
        let free = bytes(stats.free_count)
        let active = bytes(stats.active_count)
        let inactive = bytes(stats.inactive_count)
        let wired = bytes(stats.wire_count)
        let compressed = bytes(stats.compressor_page_count)
        let purgeable = bytes(stats.purgeable_count)
        let available = min(total, free + inactive + purgeable)
        let used = total > available ? total - available : 0
        let swap = swapUsage()

        return MemorySnapshot(
            total: total,
            used: used,
            available: available,
            free: free,
            active: active,
            inactive: inactive,
            wired: wired,
            compressed: compressed,
            swapUsed: swap.used,
            swapTotal: swap.total,
            pageOutBytes: bytes(stats.pageouts),
            swapOutBytes: bytes(stats.swapouts)
        )
    }

    private func bytes(_ pages: natural_t) -> UInt64 {
        UInt64(pages) * pageSize
    }

    private func bytes(_ pages: UInt64) -> UInt64 {
        pages * pageSize
    }

    private func swapUsage() -> (used: UInt64, total: UInt64) {
        var usage = xsw_usage()
        var size = MemoryLayout<xsw_usage>.stride
        let result = sysctlbyname("vm.swapusage", &usage, &size, nil, 0)

        guard result == 0 else { return (used: 0, total: 0) }
        return (used: usage.xsu_used, total: usage.xsu_total)
    }
}

private final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let sampler = MemorySampler()
    private var timer: DispatchSourceTimer?
    private var flashTimer: DispatchSourceTimer?
    private var previousSnapshot: MemorySnapshot?
    private var latestSnapshot: MemorySnapshot?
    private var latestAssessment: MemoryAssessment?
    private var currentLevel: MemoryLevel?
    private var consecutiveSwapActivitySamples = 0
    private var currentLanguage: AppLanguage = {
        let savedLanguage = UserDefaults.standard.string(forKey: languageDefaultsKey)
        return savedLanguage.flatMap(AppLanguage.init(rawValue:)) ?? .english
    }()

    private var alertFrameIndex = 0
    private var alertScale: CGFloat = 1
    private var alertIsActive = false
    private let alertScaleFrames: [CGFloat] = [
        1.00, 1.18, 1.36, 1.22, 0.96,
        1.14, 1.30, 1.15, 0.98,
        1.10, 1.22, 1.08, 1.00
    ]

    private let summaryItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let availableItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let wiredItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let compressedItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let swapUsedItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let swapActivityItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let refreshItem = NSMenuItem(title: "", action: #selector(refreshNow), keyEquivalent: "r")
    private let activityMonitorItem = NSMenuItem(title: "", action: #selector(openActivityMonitor), keyEquivalent: "")
    private let languageMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let englishItem = NSMenuItem(title: "English", action: #selector(selectEnglish), keyEquivalent: "")
    private let simplifiedChineseItem = NSMenuItem(title: "简体中文", action: #selector(selectSimplifiedChinese), keyEquivalent: "")
    private let quitItem = NSMenuItem(title: "", action: #selector(quit), keyEquivalent: "q")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        configureMenu()
        updateStaticText()
        updateMemory()
        startTimer()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.title = "Memory --"
        button.toolTip = localized("Memory Capsule", "内存胶囊")
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
    }

    private func configureMenu() {
        let menu = NSMenu()
        menu.delegate = self

        for item in [summaryItem, availableItem, wiredItem, compressedItem, swapUsedItem, swapActivityItem, stateItem] {
            item.isEnabled = false
            menu.addItem(item)
        }

        menu.addItem(.separator())

        refreshItem.target = self
        menu.addItem(refreshItem)

        activityMonitorItem.target = self
        menu.addItem(activityMonitorItem)

        let languageMenu = NSMenu()
        englishItem.target = self
        simplifiedChineseItem.target = self
        languageMenu.addItem(englishItem)
        languageMenu.addItem(simplifiedChineseItem)
        languageMenuItem.submenu = languageMenu
        menu.addItem(languageMenuItem)

        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func updateStaticText() {
        statusItem.button?.toolTip = localized("Memory Capsule", "内存胶囊")
        refreshItem.title = localized("Refresh Now", "立即刷新")
        activityMonitorItem.title = localized("Open Activity Monitor", "打开活动监视器")
        languageMenuItem.title = localized("Language", "语言")
        englishItem.title = "English"
        simplifiedChineseItem.title = "简体中文"
        englishItem.state = currentLanguage == .english ? .on : .off
        simplifiedChineseItem.state = currentLanguage == .simplifiedChinese ? .on : .off
        quitItem.title = localized("Quit Memory Capsule", "退出内存胶囊")

        guard let snapshot = latestSnapshot, let assessment = latestAssessment else {
            summaryItem.title = localized("Reading memory...", "正在读取内存...")
            availableItem.title = localized("Available: --", "可用：--")
            wiredItem.title = localized("Wired Memory: --", "固定内存：--")
            compressedItem.title = localized("Compressed Memory: --", "压缩内存：--")
            swapUsedItem.title = localized("Swap Used: --", "交换使用：--")
            swapActivityItem.title = localized("Swap Writes: --", "交换写入：--")
            stateItem.title = localized("Memory State: --", "内存状态：--")
            return
        }

        updateMenuItems(with: snapshot, assessment: assessment)
        renderStatus(with: snapshot, assessment: assessment)
    }

    private func startTimer() {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .seconds(2), leeway: .milliseconds(300))
        timer.setEventHandler { [weak self] in
            self?.updateMemory()
        }
        timer.resume()
        self.timer = timer
    }

    private func updateMemory() {
        guard let snapshot = sampler.snapshot() else {
            guard let button = statusItem.button else { return }
            button.image = nil
            button.imagePosition = .noImage
            button.title = localized("Memory ?", "内存？")
            return
        }

        let activity = swapActivity(from: previousSnapshot, to: snapshot)
        if activity.isActive {
            consecutiveSwapActivitySamples += 1
        } else {
            consecutiveSwapActivitySamples = 0
        }

        let previousLevel = currentLevel
        let assessment = assess(snapshot: snapshot, activity: activity)
        currentLevel = assessment.level
        latestSnapshot = snapshot
        latestAssessment = assessment
        previousSnapshot = snapshot

        renderStatus(with: snapshot, assessment: assessment)
        updateMenuItems(with: snapshot, assessment: assessment)

        if let previousLevel, assessment.level.rawValue > previousLevel.rawValue {
            startLevelAlert()
        }
    }

    private func swapActivity(from previous: MemorySnapshot?, to snapshot: MemorySnapshot) -> SwapActivity {
        guard let previous else { return .idle }

        return SwapActivity(
            pageOutBytes: snapshot.pageOutBytes.saturatingSubtract(previous.pageOutBytes),
            swapOutBytes: snapshot.swapOutBytes.saturatingSubtract(previous.swapOutBytes),
            swapUsedGrowthBytes: snapshot.swapUsed.saturatingSubtract(previous.swapUsed)
        )
    }

    private func assess(snapshot: MemorySnapshot, activity: SwapActivity) -> MemoryAssessment {
        let criticalThreshold = criticalSwapUsedThreshold(for: snapshot.total)
        let isSustainedSwap = consecutiveSwapActivitySamples >= criticalSwapSampleCount
        let level: MemoryLevel

        if activity.isActive, isSustainedSwap, snapshot.swapUsed >= criticalThreshold {
            level = .critical
        } else if activity.isActive {
            level = .warning
        } else {
            level = .normal
        }

        return MemoryAssessment(
            level: level,
            swapActivity: activity,
            consecutiveSwapActivitySamples: consecutiveSwapActivitySamples,
            criticalSwapUsedThreshold: criticalThreshold
        )
    }

    private func criticalSwapUsedThreshold(for totalMemory: UInt64) -> UInt64 {
        max(bytesPerGiB, totalMemory / 10)
    }

    private func renderStatus(with snapshot: MemorySnapshot, assessment: MemoryAssessment) {
        let percent = Int(snapshot.usedPercent.rounded())
        statusItem.button?.title = ""
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.image = capsuleImage(
            percent: percent,
            color: color(for: assessment.level),
            showBolt: alertIsActive,
            scale: alertScale
        )
        statusItem.button?.toolTip = tooltip(for: snapshot, assessment: assessment)
    }

    private func startLevelAlert() {
        flashTimer?.cancel()
        alertFrameIndex = 0
        alertScale = alertScaleFrames[0]
        alertIsActive = true

        if let snapshot = latestSnapshot, let assessment = latestAssessment {
            renderStatus(with: snapshot, assessment: assessment)
        }

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + .milliseconds(85), repeating: .milliseconds(85), leeway: .milliseconds(20))
        timer.setEventHandler { [weak self] in
            self?.stepLevelAlert()
        }
        timer.resume()
        flashTimer = timer
    }

    private func stepLevelAlert() {
        alertFrameIndex += 1

        guard alertFrameIndex < alertScaleFrames.count else {
            stopLevelAlert()
            return
        }

        alertScale = alertScaleFrames[alertFrameIndex]

        if let snapshot = latestSnapshot, let assessment = latestAssessment {
            renderStatus(with: snapshot, assessment: assessment)
        }
    }

    private func stopLevelAlert() {
        flashTimer?.cancel()
        flashTimer = nil
        alertFrameIndex = 0
        alertScale = 1
        alertIsActive = false

        if let snapshot = latestSnapshot, let assessment = latestAssessment {
            renderStatus(with: snapshot, assessment: assessment)
        }
    }

    private func updateMenuItems(with snapshot: MemorySnapshot, assessment: MemoryAssessment) {
        let percent = Int(snapshot.usedPercent.rounded())
        summaryItem.title = localized(
            "Used: \(formatBytes(snapshot.used)) / \(formatBytes(snapshot.total)) (\(percent)%)",
            "已用：\(formatBytes(snapshot.used)) / \(formatBytes(snapshot.total))（\(percent)%）"
        )
        availableItem.title = localized(
            "Available: \(formatBytes(snapshot.available))",
            "可用：\(formatBytes(snapshot.available))"
        )
        wiredItem.title = localized(
            "Wired Memory: \(formatBytes(snapshot.wired))",
            "固定内存：\(formatBytes(snapshot.wired))"
        )
        compressedItem.title = localized(
            "Compressed Memory: \(formatBytes(snapshot.compressed))",
            "压缩内存：\(formatBytes(snapshot.compressed))"
        )
        swapUsedItem.title = localized(
            "Swap Used: \(formatBytes(snapshot.swapUsed))",
            "交换使用：\(formatBytes(snapshot.swapUsed))"
        )
        swapActivityItem.title = localized(
            "Swap Writes: \(swapActivityText(assessment.swapActivity))",
            "交换写入：\(swapActivityText(assessment.swapActivity))"
        )
        stateItem.title = localized(
            "Memory State: \(levelName(assessment.level))",
            "内存状态：\(levelName(assessment.level))"
        )
    }

    private func tooltip(for snapshot: MemorySnapshot, assessment: MemoryAssessment) -> String {
        [
            localized("Memory Capsule", "内存胶囊"),
            localized(
                "Used: \(formatBytes(snapshot.used)) / \(formatBytes(snapshot.total))",
                "已用：\(formatBytes(snapshot.used)) / \(formatBytes(snapshot.total))"
            ),
            localized(
                "Available: \(formatBytes(snapshot.available))",
                "可用：\(formatBytes(snapshot.available))"
            ),
            localized(
                "Swap Used: \(formatBytes(snapshot.swapUsed))",
                "交换使用：\(formatBytes(snapshot.swapUsed))"
            ),
            localized(
                "Memory State: \(levelName(assessment.level))",
                "内存状态：\(levelName(assessment.level))"
            )
        ].joined(separator: "\n")
    }

    private func swapActivityText(_ activity: SwapActivity) -> String {
        guard activity.isActive else {
            return localized("Idle", "空闲")
        }

        return localized(
            "\(formatBytes(activity.writeBytes)) in the last sample",
            "最近一次采样 \(formatBytes(activity.writeBytes))"
        )
    }

    private func levelName(_ level: MemoryLevel) -> String {
        switch level {
        case .normal:
            return localized("Normal", "正常")
        case .warning:
            return localized("Swap active", "正在交换")
        case .critical:
            return localized("Sustained swapping", "持续交换")
        }
    }

    private func color(for level: MemoryLevel) -> NSColor {
        switch level {
        case .normal:
            return .systemGreen
        case .warning:
            return .systemOrange
        case .critical:
            return .systemRed
        }
    }

    private func capsuleImage(percent: Int, color: NSColor, showBolt: Bool, scale: CGFloat) -> NSImage {
        let text = "\(percent)%"
        let size = NSSize(width: showBolt ? 58 : 38, height: showBolt ? 25 : 21)
        let image = NSImage(size: size)
        image.isTemplate = false

        image.lockFocus()
        defer { image.unlockFocus() }

        let baseCapsuleSize = NSSize(width: showBolt ? 40 : 34, height: 15)
        let capsuleSize = NSSize(
            width: baseCapsuleSize.width * scale,
            height: min(showBolt ? 21 : 17.8, baseCapsuleSize.height * scale)
        )
        let capsuleRect = NSRect(
            x: (size.width - capsuleSize.width) / 2,
            y: (size.height - capsuleSize.height) / 2,
            width: capsuleSize.width,
            height: capsuleSize.height
        )
        let capsulePath = NSBezierPath(roundedRect: capsuleRect, xRadius: capsuleRect.height / 2, yRadius: capsuleRect.height / 2)

        NSGraphicsContext.current?.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = NSSize(width: 0, height: -0.8)
        shadow.shadowBlurRadius = showBolt ? 2.2 : 1.4
        shadow.shadowColor = NSColor.black.withAlphaComponent(showBolt ? 0.36 : 0.24)
        shadow.set()
        color.withAlphaComponent(showBolt ? 0.52 : 0.18).setFill()
        capsulePath.fill()
        NSGraphicsContext.current?.restoreGraphicsState()

        let baseGradient = NSGradient(colors: showBolt ? [
            color.withAlphaComponent(1.0),
            color.withAlphaComponent(0.72)
        ] : [
            NSColor.labelColor.withAlphaComponent(0.18),
            NSColor.labelColor.withAlphaComponent(0.08)
        ])
        baseGradient?.draw(in: capsulePath, angle: -90)

        NSGraphicsContext.current?.saveGraphicsState()
        capsulePath.addClip()
        let fillRatio = CGFloat(min(max(percent, 0), 100)) / 100
        let fillRect = NSRect(
            x: capsuleRect.minX,
            y: capsuleRect.minY,
            width: max(capsuleRect.height * 0.62, capsuleRect.width * fillRatio),
            height: capsuleRect.height
        )
        let fillPath = NSBezierPath(rect: fillRect)
        let fillGradient = NSGradient(colors: [
            color.withAlphaComponent(showBolt ? 0.98 : 0.94),
            color.withAlphaComponent(showBolt ? 0.80 : 0.68)
        ])
        fillGradient?.draw(in: fillPath, angle: -90)

        let highlightRect = NSRect(
            x: capsuleRect.minX + 2.4,
            y: capsuleRect.midY + 1.5,
            width: capsuleRect.width - 5.8,
            height: 2.8
        )
        let highlightPath = NSBezierPath(
            roundedRect: highlightRect,
            xRadius: highlightRect.height / 2,
            yRadius: highlightRect.height / 2
        )
        NSColor.white.withAlphaComponent(showBolt ? 0.46 : 0.32).setFill()
        highlightPath.fill()
        NSGraphicsContext.current?.restoreGraphicsState()

        (showBolt ? NSColor.white.withAlphaComponent(0.7) : color.withAlphaComponent(0.95)).setStroke()
        capsulePath.lineWidth = showBolt ? 1.4 : 1.2
        capsulePath.stroke()

        let innerStroke = NSBezierPath(
            roundedRect: capsuleRect.insetBy(dx: 1, dy: 1),
            xRadius: (capsuleRect.height - 2) / 2,
            yRadius: (capsuleRect.height - 2) / 2
        )
        NSColor.white.withAlphaComponent(0.25).setStroke()
        innerStroke.lineWidth = 0.8
        innerStroke.stroke()

        let font = capsuleFont(size: 10.5)

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let attributedText = NSAttributedString(string: text, attributes: attributes)
        let textSize = attributedText.size()

        let textShadow = NSShadow()
        textShadow.shadowOffset = NSSize(width: 0, height: -0.5)
        textShadow.shadowBlurRadius = 0.8
        textShadow.shadowColor = NSColor.black.withAlphaComponent(0.3)

        NSGraphicsContext.current?.saveGraphicsState()
        textShadow.set()
        let textPoint = NSPoint(
            x: capsuleRect.midX - textSize.width / 2,
            y: capsuleRect.midY - textSize.height / 2 + 0.35
        )
        attributedText.draw(at: textPoint)

        if showBolt {
            let bolt = "⚡" as NSString
            let boltFont = NSFont.systemFont(ofSize: 17.5 * min(scale, 1.2), weight: .heavy)
            let boltAttributes: [NSAttributedString.Key: Any] = [
                .font: boltFont,
                .foregroundColor: NSColor.white.withAlphaComponent(0.96)
            ]
            let boltSize = bolt.size(withAttributes: boltAttributes)
            let boltPoint = NSPoint(
                x: capsuleRect.midX - boltSize.width / 2,
                y: capsuleRect.midY - boltSize.height / 2 + 1.0
            )
            bolt.draw(at: boltPoint, withAttributes: boltAttributes)
        }
        NSGraphicsContext.current?.restoreGraphicsState()

        return image
    }

    private func capsuleFont(size: CGFloat) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        guard
            let roundedDescriptor = base.fontDescriptor.withDesign(.rounded),
            let roundedFont = NSFont(descriptor: roundedDescriptor, size: size)
        else {
            return base
        }
        return roundedFont
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        if bytes >= bytesPerGiB {
            let gib = Double(bytes) / Double(bytesPerGiB)
            return gib >= 10 ? String(format: "%.0f GB", gib) : String(format: "%.1f GB", gib)
        }

        if bytes >= bytesPerMiB {
            let mib = Double(bytes) / Double(bytesPerMiB)
            return mib >= 10 ? String(format: "%.0f MB", mib) : String(format: "%.1f MB", mib)
        }

        if bytes >= 1024 {
            let kib = Double(bytes) / 1024
            return kib >= 10 ? String(format: "%.0f KB", kib) : String(format: "%.1f KB", kib)
        }

        guard bytes > 0 else { return "0 B" }
        return "\(bytes) B"
    }

    private func localized(_ english: String, _ simplifiedChinese: String) -> String {
        currentLanguage == .english ? english : simplifiedChinese
    }

    func menuWillOpen(_ menu: NSMenu) {
        updateMemory()
    }

    @objc private func refreshNow() {
        updateMemory()
    }

    @objc private func openActivityMonitor() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    @objc private func selectEnglish() {
        setLanguage(.english)
    }

    @objc private func selectSimplifiedChinese() {
        setLanguage(.simplifiedChinese)
    }

    private func setLanguage(_ language: AppLanguage) {
        guard currentLanguage != language else { return }
        currentLanguage = language
        UserDefaults.standard.set(language.rawValue, forKey: languageDefaultsKey)
        updateStaticText()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

private extension UInt64 {
    func saturatingSubtract(_ other: UInt64) -> UInt64 {
        self >= other ? self - other : 0
    }
}

private let app = NSApplication.shared
private let delegate = AppDelegate()
app.delegate = delegate
app.run()
