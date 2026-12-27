import Foundation

/// 常驻 App 条目（悬停 0.3 秒展开）
struct PinnedAppItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var bundleIdentifier: String
    var name: String
    var appPath: String
    var customAngleDeg: Double? = nil
}

/// 限时常显任务 App 条目（围绕悬浮球半圆弧形常驻，到期自动收起；支持无限常显）
struct TimedAppItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var bundleIdentifier: String
    var name: String
    var appPath: String
    var durationSeconds: TimeInterval
    var expiresAt: Date
    var isUnlimited: Bool = false
    var customAngleDeg: Double? = nil

    enum CodingKeys: String, CodingKey {
        case id, bundleIdentifier, name, appPath, durationSeconds, expiresAt, isUnlimited, customAngleDeg
    }

    init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        name: String,
        appPath: String,
        durationSeconds: TimeInterval,
        expiresAt: Date,
        isUnlimited: Bool = false,
        customAngleDeg: Double? = nil
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.appPath = appPath
        self.durationSeconds = durationSeconds
        self.expiresAt = expiresAt
        self.isUnlimited = isUnlimited
        self.customAngleDeg = customAngleDeg
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        bundleIdentifier = try c.decode(String.self, forKey: .bundleIdentifier)
        name = try c.decode(String.self, forKey: .name)
        appPath = try c.decode(String.self, forKey: .appPath)
        durationSeconds = try c.decode(TimeInterval.self, forKey: .durationSeconds)
        expiresAt = try c.decode(Date.self, forKey: .expiresAt)
        isUnlimited = try c.decodeIfPresent(Bool.self, forKey: .isUnlimited) ?? false
        customAngleDeg = try c.decodeIfPresent(Double.self, forKey: .customAngleDeg)
    }

    var remainingSeconds: TimeInterval {
        if isUnlimited { return .infinity }
        return max(0, expiresAt.timeIntervalSinceNow)
    }

    var progress: Double {
        if isUnlimited { return 1.0 }
        guard durationSeconds > 0 else { return 0 }
        return min(1.0, max(0.0, remainingSeconds / durationSeconds))
    }

    var isExpired: Bool {
        if isUnlimited { return false }
        return expiresAt <= Date()
    }
}

/// 可供选择的本机 App 信息
struct InstalledAppInfo: Identifiable, Equatable {
    var id: String { appPath }
    let bundleIdentifier: String
    let name: String
    let appPath: String
    let isRunning: Bool
}
