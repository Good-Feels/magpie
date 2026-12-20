import Foundation

/// Shared retention semantics for capture and Settings. Zero explicitly means unlimited.
public enum HistorySettings {
    public static let key = "maxHistorySize"
    public static let defaultLimit = 200

    /// Persist the first choice so a fresh library with clips won't look like
    /// a legacy unlimited library on its next launch.
    public static func prepare(defaults: UserDefaults, hasExistingHistory: Bool) {
        guard defaults.object(forKey: key) == nil else { return }
        defaults.set(hasExistingHistory ? 0 : defaultLimit, forKey: key)
    }

    public static func limit(in defaults: UserDefaults) -> Int {
        guard defaults.object(forKey: key) != nil else { return defaultLimit }
        let stored = defaults.integer(forKey: key)
        return stored >= 0 ? stored : defaultLimit
    }
}
