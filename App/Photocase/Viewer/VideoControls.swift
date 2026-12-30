import PhotocaseAppModel
import SwiftUI

/// The controls of every video (VIEWER-21.2). The model says when they are there (VIEWER-41.1).
struct VideoControls: View {
    let model: AppModel
    let viewer: Viewer
    let playback: Playback
    @State private var hasPointer = false
    @State private var hasOpenMenu = false
    /// Whether a person holds the knob of the line, also where the pointer has left the controls with it.
    @State private var isMoved = false
    @FocusState private var focus: Part?
    @Environment(\.accessibilityVoiceOverEnabled) private var hasVoiceOver

    private enum Part { case sound, back, play, forward, loop, line }

    private struct Hold: Equatable {
        var player: ObjectIdentifier
        var isHeld: Bool
    }

    private var isHeld: Bool { hasPointer || hasOpenMenu || isMoved || focus != nil || hasVoiceOver }

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                sound.focused($focus, equals: .sound)
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    skip(.skipBack, "gobackward", by: -model.skipSeconds).focused($focus, equals: .back)
                    play.focused($focus, equals: .play)
                    skip(.skipForward, "goforward", by: model.skipSeconds).focused($focus, equals: .forward)
                }
                Spacer(minLength: 0)
                loop.focused($focus, equals: .loop)
            }
            HStack(spacing: 10) {
                time(playback.time)
                line.focused($focus, equals: .line)
                if playback.length > 0 { time(playback.length - playback.time, isLeft: true) }
            }
            .padding(.horizontal, 8)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 10)
        .frame(maxWidth: 420)
        // Between the buttons too: two quick presses there would close the photo.
        .contentShape(.rect)
        .onTapGesture {}
        .glassEffect(in: .rect(cornerRadius: 20))
        #if os(macOS)
            .onHover { hasPointer = $0 }
            // A menu of the menu bar is none of theirs.
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
                hasOpenMenu = hasPointer
            }
            .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
                hasOpenMenu = false
            }
            // For each video anew: the model forgets it with the photo, and this view can stay for the next video.
            .onChange(of: Hold(player: ObjectIdentifier(playback), isHeld: isHeld), initial: true) {
                model.holdControls(isHeld)
            }
            // They fade first, and by then the next video can have some that are held.
            .onDisappear { if model.player == nil || model.player === playback { model.holdControls(false) } }
        #endif
    }

    private var sound: some View {
        Button {
            model.setMuted(!viewer.isMuted)
        } label: {
            icon(viewer.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", viewer.isMuted ? "打開聲音" : "關掉聲音")
        }
        .help(viewer.isMuted ? "打開聲音" : "關掉聲音")
    }

    private var play: some View {
        Button {
            model.setPlaying(!viewer.isPlaying)
            model.movePointer()
        } label: {
            icon(viewer.isPlaying ? "pause.fill" : "play.fill", viewer.isPlaying ? "暫停" : "播放", font: .title)
        }
        .help(Text(verbatim: model.state(of: .playPause).help))
    }

    /// It calls the model and not the command, which is off while a person types.
    private func skip(_ command: Command, _ symbol: String, by seconds: Int) -> some View {
        let state = model.state(of: command)
        return Button {
            model.skip(by: seconds)
        } label: {
            Label {
                Text(verbatim: state.title)
            } icon: {
                Image(systemName: "\(symbol).\(model.skipSeconds)")
            }
            .modifier(Icon())
        }
        .help(Text(verbatim: state.help))
        .contextMenu {
            Picker(
                "秒數",
                selection: Binding {
                    model.skipSeconds
                } set: {
                    model.setSkipSeconds($0)
                }
            ) {
                ForEach(AppModel.skipChoices, id: \.self) { Text("\($0) 秒").tag($0) }
            }
            .pickerStyle(.inline)
        }
    }

    private var loop: some View {
        let state = model.state(of: .loop)
        return Button {
            model.setLoops(!viewer.loops)
        } label: {
            Label {
                Text(verbatim: state.title)
            } icon: {
                Image(systemName: "repeat")
            }
            .modifier(Icon())
            // Not by a colour alone.
            .background { if viewer.loops { Circle().fill(.primary.opacity(0.2)).padding(4) } }
        }
        .help(Text(verbatim: state.help))
        .accessibilityAddTraits(viewer.loops ? .isSelected : [])
    }

    private var line: some View {
        Slider(
            value: Binding {
                min(playback.time, playback.length)
            } set: {
                playback.seek(to: $0)
            }, in: 0...(playback.length > 0 ? playback.length : 1)
        ) {
            Text("位置")
        } onEditingChanged: {
            isMoved = $0
        }
        .labelsHidden()
        .disabled(playback.length <= 0)
        .controlSize(.mini)
        .accessibilityValue(Text(Duration.seconds(playback.time.rounded(.down)), format: Self.clock))
    }

    private static let clock = Duration.TimeFormatStyle(pattern: .minuteSecond)

    private struct Icon: ViewModifier {
        var font = Font.title3

        func body(content: Content) -> some View {
            content.labelStyle(.iconOnly).font(font).frame(width: 40, height: 40).contentShape(.rect)
        }
    }

    private func icon(_ symbol: String, _ name: LocalizedStringKey, font: Font = .title3) -> some View {
        Label(name, systemImage: symbol).modifier(Icon(font: font))
    }

    /// - Parameter isLeft: Whether it is what is left of the video, which has a minus before it.
    private func time(_ seconds: Double, isLeft: Bool = false) -> some View {
        let whole = Duration.seconds(isLeft ? max(0, seconds).rounded(.up) : seconds.rounded(.down))
        return Text(verbatim: (isLeft ? "−" : "") + whole.formatted(Self.clock)).font(.caption).monospacedDigit()
    }
}
