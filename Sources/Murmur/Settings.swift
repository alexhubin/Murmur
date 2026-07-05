import Foundation

/// os.Logger subsystem, derived from the bundle id so it never drifts from
/// the actual identifier.
nonisolated let loggingSubsystem = Bundle.main.bundleIdentifier ?? "com.ohubin.murmur"

enum SettingsKeys {
    static let apiKey = "groqApiKey"
    static let cleanupModel = "cleanupModel"
}

enum CleanupModels {
    static let all = [
        "openai/gpt-oss-20b",
        "llama-3.3-70b-versatile",
        "llama-3.1-8b-instant",
    ]
    static let `default` = "openai/gpt-oss-20b"
}
