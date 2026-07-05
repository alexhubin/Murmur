import SwiftUI

/// Content of the floating dictation pill.
struct OverlayView: View {
    let controller: DictationController

    private static let pillColor = Color.black.opacity(0.82)

    var body: some View {
        content
            .padding(.horizontal, 18)
            .frame(height: 40)
            .background {
                Capsule()
                    .fill(Self.pillColor)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
            }
            .overlay(alignment: .top) {
                // The pill is a cat too.
                HStack(spacing: 38) {
                    EarShape()
                        .fill(Self.pillColor)
                        .frame(width: 15, height: 12)
                        .rotationEffect(.degrees(-8))
                    EarShape()
                        .fill(Self.pillColor)
                        .frame(width: 15, height: 12)
                        .rotationEffect(.degrees(8))
                }
                .offset(y: -8)
            }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 5)
            .scaleEffect(controller.phase == .idle ? 0.85 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.35), value: controller.phase == .idle)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch controller.phase {
        case .idle:
            EmptyView()
        case .recording:
            WaveformBars(level: controller.recorder.audioLevel)
        case .transcribing, .cleaning:
            HStack(spacing: 8) {
                ProcessingDots()
                Text(controller.phase == .transcribing ? "Transcribing" : "Cleaning up")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
        case .pasting:
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Inserting")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }
}

/// Voice-reactive waveform: bar heights ride a traveling sine wave scaled by
/// the live microphone level.
struct WaveformBars: View {
    var level: Float

    private static let barCount = 16

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 3) {
                ForEach(0..<Self.barCount, id: \.self) { index in
                    Capsule()
                        .fill(.white)
                        .frame(width: 3, height: barHeight(index: index, time: time))
                }
            }
        }
        .frame(height: 26)
    }

    private func barHeight(index: Int, time: TimeInterval) -> CGFloat {
        // Two offset sine waves make the motion feel less mechanical.
        let travel = sin(time * 9 + Double(index) * 0.9) * 0.5 + 0.5
        let shimmer = sin(time * 5.3 - Double(index) * 1.7) * 0.5 + 0.5
        let shape = 0.35 + 0.65 * (travel * 0.7 + shimmer * 0.3)
        // Speech peaks are well below full scale — boost so it looks alive.
        let amplitude = CGFloat(min(1, level * 3.5))
        return 3 + 23 * CGFloat(shape) * amplitude
    }
}

/// Rounded-tip triangle for the pill's cat ears.
struct EarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tipLeft = CGPoint(x: rect.midX - rect.width * 0.13, y: rect.minY + rect.height * 0.18)
        let tipRight = CGPoint(x: rect.midX + rect.width * 0.13, y: rect.minY + rect.height * 0.18)
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: tipLeft)
        path.addQuadCurve(to: tipRight, control: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct ProcessingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(.white)
                        .frame(width: 5, height: 5)
                        .opacity(0.25 + 0.75 * (sin(time * 5 + Double(index) * 0.9) * 0.5 + 0.5))
                }
            }
        }
    }
}
