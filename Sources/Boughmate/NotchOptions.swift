import SwiftUI

enum NotchTrigger: String, CaseIterable {
    case click
    case hover

    var title: String {
        switch self {
        case .click: "點擊"
        case .hover: "滑鼠停留"
        }
    }
}

enum NotchMotion: String {
    case standard
    case smooth
    case off

    func duration(expanding: Bool) -> TimeInterval {
        switch self {
        case .standard: expanding ? 0.25 : 0.19
        case .smooth: expanding ? 0.29 : 0.24
        case .off: 0
        }
    }
}

struct DisplayOption: Identifiable {
    let id: String
    let name: String
}

enum LyricTransition: String, CaseIterable {
    case rise, fade, off

    var title: String {
        switch self {
        case .rise: "上滑"
        case .fade: "淡入淡出"
        case .off: "關閉"
        }
    }
}

enum PlaybackTheme: String, CaseIterable {
    case mint, blue, rose, amber, graphite

    var title: String {
        switch self {
        case .mint: "薄荷綠"
        case .blue: "霧藍"
        case .rose: "玫瑰"
        case .amber: "琥珀"
        case .graphite: "石墨灰"
        }
    }

    var accent: Color {
        switch self {
        case .mint: Color(red: 0.65, green: 0.88, blue: 0.78)
        case .blue: Color(red: 0.62, green: 0.78, blue: 0.99)
        case .rose: Color(red: 0.99, green: 0.67, blue: 0.75)
        case .amber: Color(red: 0.98, green: 0.79, blue: 0.51)
        case .graphite: Color(red: 0.79, green: 0.81, blue: 0.84)
        }
    }

}

/// The pages of the window: reports to read, then the settings.
enum SettingsCategory: String, CaseIterable, Identifiable {
    case overview, usageReport, agentReport
    case general, notch, music, status, aiUsage, calendar, pet, notifications

    static let reports: [Self] = [.overview, .usageReport, .agentReport]
    static let settings = allCases.filter { !reports.contains($0) }

    var id: Self { self }

    var title: String {
        switch self {
        case .overview: "總覽"
        case .usageReport: "用量報告"
        case .agentReport: "Agent 工作"
        case .general: "一般"
        case .notch: "瀏海"
        case .music: "音樂"
        case .status: NotchTab.status.title
        case .aiUsage: NotchTab.aiUsage.title
        case .calendar: NotchTab.calendar.title
        case .pet: "寵物"
        case .notifications: "通知"
        }
    }

    var icon: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .usageReport: "chart.line.uptrend.xyaxis"
        case .agentReport: "person.2"
        case .general: "gearshape"
        case .notch: "rectangle.topthird.inset.filled"
        case .music: "music.note"
        case .status: "waveform.path"
        case .aiUsage: "chart.bar.xaxis"
        case .calendar: "calendar"
        case .pet: "pawprint"
        case .notifications: "bell"
        }
    }
}

/// The raw values are saved with the pinned tabs, so they stay as they were when the names changed.
enum NotchTab: String, CaseIterable {
    case home = "首頁"
    case music = "音樂"
    case status = "Status"
    case aiUsage = "AI Usage"
    case agents = "樹屋" // i18n-ignore: the saved name of what is now 冒險
    case timer = "計時器"
    case calendar = "行事曆"
    case keepAwake = "保持喚醒"
    case shelf = "檔案暫存"
    case mirror = "鏡子"
    case devServers = "開發伺服器"
    case appManager = "App 總管"

    static let defaultPinnedApps: [Self] = [.music, .status]
    static let apps: [Self] = defaultPinnedApps
        + [.aiUsage, .agents, .timer, .calendar, .keepAwake, .shelf, .mirror, .devServers]

    var icon: String {
        switch self {
        case .home: "house"
        case .music: "music.note"
        case .status: "waveform.path"
        case .aiUsage: "chart.bar.xaxis"
        case .agents: "shield.lefthalf.filled"
        case .timer: "timer"
        case .calendar: "calendar"
        case .keepAwake: "cup.and.saucer"
        case .shelf: "tray"
        case .mirror: "person.crop.square"
        case .devServers: "server.rack"
        case .appManager: "square.grid.2x2"
        }
    }

    /// The name shown on the tab, in the App manager and in Settings, before translation.
    var title: String {
        switch self {
        case .status: "系統狀態"
        case .aiUsage: "AI 額度"
        case .agents: "冒險"
        default: rawValue
        }
    }
}

enum CompactContent: String, CaseIterable {
    case automatic, agents, music, status, aiUsage, none

    var title: String {
        switch self {
        case .automatic: "自動"
        case .agents: "冒險"
        case .music: "音樂"
        case .status: "狀態摘要"
        case .aiUsage: "AI 額度"
        case .none: "無"
        }
    }
}

enum CompactMusicPreview: String, CaseIterable {
    case title, lyrics

    var title: String {
        switch self {
        case .title: "曲名"
        case .lyrics: "歌詞（找不到時顯示曲名）"
        }
    }
}

enum CompactLyricsPlacement: String, CaseIterable {
    case inNotch, belowNotch

    var title: String {
        switch self {
        case .inNotch: "瀏海內"
        case .belowNotch: "瀏海下方"
        }
    }
}

enum CompactStatusMetric: String, CaseIterable, Identifiable {
    case cpu, memory, battery, thermal, disk, network, codex, claude

    var id: Self { self }

    /// Read from SystemStatus; the AI quotas come from Codex and Claude Code instead.
    var isSystem: Bool { self != .codex && self != .claude }

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "記憶體"
        case .battery: "電池"
        case .thermal: "散熱"
        case .disk: "磁碟"
        case .network: "網路"
        case .codex: "Codex"
        case .claude: "Claude"
        }
    }

    var icon: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .battery: "battery.50percent"
        case .thermal: "thermometer.medium"
        case .disk: "internaldrive"
        case .network: "network"
        case .codex: "terminal"
        case .claude: "asterisk"
        }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(range.upperBound, max(range.lowerBound, self))
    }
}
