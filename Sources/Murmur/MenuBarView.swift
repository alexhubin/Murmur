import AppKit
import SwiftUI

struct MenuBarView: View {
    let controller: DictationController
    @AppStorage(SettingsKeys.cleanupModel) private var cleanupModel = CleanupModels.default
    @AppStorage(SettingsKeys.apiKey) private var apiKey = ""

    private var recorder: AudioRecorder { controller.recorder }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                hotkeyCard

                if recorder.microphoneUndetermined {
                    microphoneRequestCard
                } else if recorder.permissionDenied {
                    warningCard(
                        icon: "mic.slash.fill",
                        text: "Microphone access is denied.",
                        buttonTitle: "Open System Settings",
                        url: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
                    )
                }

                if let message = controller.lastError ?? recorder.errorMessage {
                    errorCard(message)
                }

                if let transcript = controller.lastTranscript {
                    transcriptCard(transcript)
                }
            }
            .padding(14)

            Divider()

            settingsSection
                .padding(14)

            Divider()

            footer
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
        }
        .frame(width: 320)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 10) {
            MascotBadge(mood: controller.mood, size: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text("Murmur")
                    .font(.system(.headline, design: .rounded))
                Text("Voice dictation")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 5) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(controller.phase.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(.quaternary.opacity(0.5)))
        }
    }

    private var statusColor: Color {
        switch controller.phase {
        case .idle: .green
        case .recording: .red
        case .transcribing, .cleaning, .pasting: .orange
        }
    }

    // MARK: - Cards

    @ViewBuilder
    private var hotkeyCard: some View {
        if controller.hotkeyActive {
            HStack(spacing: 8) {
                Image(systemName: "keyboard")
                    .foregroundStyle(.secondary)
                (Text("Hold ") + Text("right ⌥").bold() + Text(" in any app and speak"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(cardBackground)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("The global hotkey needs Accessibility permission.")
                        .font(.caption)
                }
                HStack {
                    Button("Grant Access…") {
                        controller.requestAccessibility()
                        openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                    }
                    Button("Recheck") {
                        controller.refreshAccessibility()
                    }
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(cardBackground)
        }
    }

    private func transcriptCard(_ transcript: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Last transcript", systemImage: "text.quote")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(transcript)
                .font(.caption)
                .lineLimit(4)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(cardBackground)
    }

    private var microphoneRequestCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "mic.badge.plus")
                    .foregroundStyle(.orange)
                Text("Microphone access hasn't been granted yet.")
                    .font(.caption)
            }
            Button("Enable Microphone…") {
                Task { await recorder.requestMicrophonePermission() }
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(cardBackground)
    }

    private func warningCard(icon: String, text: String, buttonTitle: String, url: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(.red)
                Text(text)
                    .font(.caption)
            }
            Button(buttonTitle) {
                openSettings(url)
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(cardBackground)
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "xmark.octagon.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.caption)
                .lineLimit(4)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(.quaternary.opacity(0.4))
    }

    // MARK: - Settings

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Settings")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            LabeledContent {
                Picker("", selection: $cleanupModel) {
                    ForEach(CleanupModels.all, id: \.self) { model in
                        Text(model.replacingOccurrences(of: "openai/", with: ""))
                            .tag(model)
                    }
                }
                .labelsHidden()
                .fixedSize()
            } label: {
                Label("Cleanup model", systemImage: "wand.and.stars")
                    .font(.caption)
            }

            VStack(alignment: .leading, spacing: 3) {
                Label("Groq API key", systemImage: "key.fill")
                    .font(.caption)
                SecureField("Using GROQ_API_KEY from .env", text: $apiKey)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Text("v0.1")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            Spacer()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .controlSize(.small)
        }
    }

    private func openSettings(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
