import Foundation

/// Reads KEY=VALUE pairs from a `.env` file at the project root.
///
/// The app runs as a bundle, so "project root" is resolved from several
/// candidates: the working directory, two levels above the bundle
/// (build/Murmur.app), and the source tree this file was compiled from.
enum EnvFile {
    static func value(for key: String) -> String? {
        for url in candidates() {
            guard let contents = try? String(contentsOf: url, encoding: .utf8) else { continue }
            if let value = parse(contents)[key], !value.isEmpty {
                return value
            }
        }
        return nil
    }

    private static func candidates() -> [URL] {
        [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
            Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent(),
            URL(fileURLWithPath: #filePath) // Sources/Murmur/EnvFile.swift
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent(),
        ].map { $0.appendingPathComponent(".env") }
    }

    private static func parse(_ contents: String) -> [String: String] {
        var result: [String: String] = [:]
        for line in contents.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#"),
                  let separator = trimmed.firstIndex(of: "=")
            else { continue }
            let key = String(trimmed[..<separator]).trimmingCharacters(in: .whitespaces)
            var value = String(trimmed[trimmed.index(after: separator)...]).trimmingCharacters(in: .whitespaces)
            if value.count >= 2,
               (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
                value = String(value.dropFirst().dropLast())
            }
            result[key] = value
        }
        return result
    }
}
