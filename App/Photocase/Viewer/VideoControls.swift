import PhotocaseAppModel
import SwiftUI

/// The controls of a video where the system's cannot stay on the screen while it is zoomed (VIEWER-21.1): what those
/// have, without picture in picture and AirPlay.
struct VideoControls: View {
    let model: AppModel
    let viewer: Viewer
    let playback: Playback

    var body: some View {
        HStack(spacing: 12) {
            Button {
                model.setPlaying(!viewer.isPlaying)
            } label: {
                icon(viewer.isPlaying ? "pause.fill" : "play.fill", viewer.isPlaying ? "暫停" : "播放")
            }
            .help(Text(verbatim: model.state(of: .playPause).help))
            time(playback.time)
            Slider(
                value: Binding {
                    min(playback.time, playback.length)
                } set: {
                    playback.seek(to: $0)
                }, in: 0...max(playback.length, 0.1)
            ) { Text("位置") }
            .labelsHidden()
            .controlSize(.mini)
            .accessibilityValue(Text(Duration.seconds(playback.time.rounded(.down)), format: Self.clock))
            time(playback.length)
            Button {
                model.setMuted(!viewer.isMuted)
            } label: {
                icon(viewer.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", viewer.isMuted ? "打開聲音" : "關掉聲音")
            }
            .help(viewer.isMuted ? "打開聲音" : "關掉聲音")
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .frame(maxWidth: 560)
        .glassEffect()
    }

    private static let clock = Duration.TimeFormatStyle(pattern: .minuteSecond)

    private func icon(_ symbol: String, _ name: LocalizedStringKey) -> some View {
        Label(name, systemImage: symbol)
            .labelStyle(.iconOnly)
            .font(.title3)
            .frame(width: 40, height: 40)
            .contentShape(.rect)
    }

    private func time(_ seconds: Double) -> some View {
        Text(Duration.seconds(seconds.rounded(.down)), format: Self.clock)
            .font(.caption)
            .monospacedDigit()
    }
}
