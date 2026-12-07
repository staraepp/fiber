import AVKit
import CoreImage
import MediaPlayer
import SwiftUI

/// A small blurred texture, prepared once per cover. Core Animation moves
/// independent layers; SwiftUI and the image filters do no per-frame work.
struct PlayerBackdrop: View {
    let palette: ArtPalette
    var artwork: Artwork = .none
    var isAnimating: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var texture: UIImage?

    var body: some View {
        ZStack {
            Theme.ink
            LavaArtwork(texture: texture, moving: isAnimating && !reduceMotion && scenePhase == .active)
            LinearGradient(colors: [.black.opacity(0.22), .black.opacity(0.68)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .task(id: artwork) {
            guard let image = await ArtworkLoader.shared.image(for: artwork, pixels: 240) else { texture = nil; return }
            let blurred = await Task.detached(priority: .utility) { Self.blur(image) }.value
            guard !Task.isCancelled else { return }
            texture = blurred
        }
    }

    nonisolated private static func blur(_ image: UIImage) -> UIImage {
        guard let source = CIImage(image: image),
              let cg = CIContext(options: [.useSoftwareRenderer: false]).createCGImage(
                source.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.45]).clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 18]), from: source.extent)
        else { return image }
        return UIImage(cgImage: cg)
    }
}

private struct LavaArtwork: UIViewRepresentable {
    let texture: UIImage?
    let moving: Bool
    func makeUIView(context: Context) -> LavaArtworkView { LavaArtworkView() }
    func updateUIView(_ view: LavaArtworkView, context: Context) { view.update(texture, moving: moving) }
}

private final class LavaArtworkView: UIView {
    private let fields = (0..<4).map { _ in CALayer() }
    private var lastImage: UIImage?
    private var animating = false
    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        for (index, field) in fields.enumerated() {
            field.contentsGravity = .resizeAspectFill
            field.opacity = index == 0 ? 1 : 0.9
            if index > 0 {
                field.contentsRect = CGRect(x: index == 2 ? 0.5 : 0, y: index == 3 ? 0.5 : 0, width: 0.5, height: 0.5)
                let mask = CAGradientLayer()
                mask.type = .radial
                mask.colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.75).cgColor, UIColor.clear.cgColor]
                mask.locations = [0, 0.35, 1]
                mask.startPoint = CGPoint(x: 0.5, y: 0.5)
                mask.endPoint = CGPoint(x: 1, y: 1)
                field.mask = mask
            }
            layer.addSublayer(field)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for (index, field) in fields.enumerated() {
            if index == 0 { field.frame = bounds.insetBy(dx: -bounds.width * 0.25, dy: -bounds.height * 0.25) }
            else {
                let centers: [CGPoint] = [CGPoint(x: 0.2, y: 0.25), CGPoint(x: 0.8, y: 0.4), CGPoint(x: 0.45, y: 0.85)]
                let c = centers[index - 1]
                field.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height * 1.3)
                field.position = CGPoint(x: bounds.width * c.x, y: bounds.height * c.y)
                field.mask?.frame = field.bounds
            }
        }
        CATransaction.commit()
    }
    func update(_ image: UIImage?, moving: Bool) {
        if image !== lastImage {
            lastImage = image
            for field in fields { field.contents = image?.cgImage }
        }
        guard moving != animating else { return }
        animating = moving
        for (index, field) in fields.enumerated() {
            if moving {
                let motion = CAKeyframeAnimation(keyPath: "transform")
                let sign: CGFloat = index.isMultiple(of: 2) ? 1 : -1
                motion.values = (0...4).map { step -> NSValue in
                    let phase = CGFloat(step) * .pi / 2
                    var transform = CATransform3DMakeTranslation(sin(phase) * 100 * sign, cos(phase) * 75 * sign, 0)
                    transform = CATransform3DRotate(transform, sin(phase) * 0.35 * sign + CGFloat(index) * 1.8, 0, 0, 1)
                    transform = CATransform3DScale(transform, 1.1 + sin(phase) * 0.16, 1.1 - sin(phase) * 0.16, 1)
                    return NSValue(caTransform3D: transform)
                }
                motion.duration = Double(22 + index * 7)
                motion.repeatCount = .infinity
                motion.calculationMode = .cubic
                field.add(motion, forKey: "lava")
            } else {
                if let presentation = field.presentation() { field.transform = presentation.transform }
                field.removeAnimation(forKey: "lava")
            }
        }
    }
}

/// The playback position, drawn as a stitched line: dashes for what is still to
/// come, solid thread for what has played, and a knot at the playhead. It
/// thickens while dragged and only seeks on release.
struct Scrubber: View {
    let elapsed: TimeInterval
    let duration: TimeInterval
    /// Nil when the service can't seek: the line then only shows progress.
    let onSeek: ((TimeInterval) -> Void)?

    @State private var dragFraction: Double?

    private var fraction: Double {
        dragFraction ?? (duration > 0 ? min(max(elapsed / duration, 0), 1) : 0)
    }

    var body: some View {
        let shown = fraction * duration
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let isDragging = dragFraction != nil
                Canvas { context, size in
                    let y = size.height / 2
                    let x = size.width * fraction
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: size.width, y: y))
                    // The stitches are drawn from the left edge, so they stay put as the song moves.
                    context.stroke(line, with: .color(Theme.paper.opacity(0.34)),
                                   style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: []))
                    var played = Path()
                    played.move(to: CGPoint(x: 0, y: y))
                    played.addLine(to: CGPoint(x: x, y: y))
                    context.stroke(played, with: .color(Theme.thread),
                                   style: StrokeStyle(lineWidth: isDragging ? 4 : 3, lineCap: .round))
                    let knot: CGFloat = isDragging ? 8 : 5.5
                    context.fill(Path(ellipseIn: CGRect(x: x - knot, y: y - knot, width: knot * 2, height: knot * 2)),
                                 with: .color(Theme.thread))
                }
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard onSeek != nil else { return }
                            dragFraction = min(max(value.location.x / proxy.size.width, 0), 1)
                        }
                        .onEnded { _ in
                            if let dragFraction { onSeek?(dragFraction * duration) }
                            dragFraction = nil
                        })
                .animation(.spring(duration: 0.3), value: isDragging)
            }
            .frame(height: 28)
            HStack {
                Text(shown.clockText)
                Spacer()
                Text("-" + max(duration - shown, 0).clockText)
            }
            .font(.caption2.weight(.medium).monospacedDigit())
            .foregroundStyle(Theme.paper.opacity(dragFraction == nil ? 0.55 : 0.9))
        }
        .accessibilityElement()
        .accessibilityLabel("Track position")
        .accessibilityValue("\(shown.clockText) of \(duration.clockText)")
        .accessibilityAdjustableAction { direction in
            guard let onSeek else { return }
            onSeek(elapsed + (direction == .increment ? 15 : -15))
        }
    }
}

/// UIKit handles continuous tracking directly, without a SwiftUI/KVO feedback loop.
struct VolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.showsRouteButton = false
        view.tintColor = UIColor(Theme.paper)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return view
    }
    func updateUIView(_ view: MPVolumeView, context: Context) {}
}

/// The system's output picker (AirPlay, Bluetooth, speakers).
struct RoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = UIColor.white.withAlphaComponent(0.75)
        view.activeTintColor = .white
        view.prioritizesVideoDevices = false
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

/// Previous, play or pause, next. The middle button is paper when it invites you
/// to play and thread-coloured while the song is playing.
struct TransportButtons: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let playback = app.playback
        HStack(spacing: 18) {
            button("backward.end.fill", label: "Previous") { playback.previous() }
            Button {
                playback.togglePlayPause()
            } label: {
                ZStack {
                    if playback.status == .loading {
                        ProgressView().controlSize(.large).tint(Theme.ink)
                    } else {
                        Image(systemName: playback.status.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(Theme.ink)
                            .contentTransition(.symbolEffect(.replace.downUp))
                    }
                }
                .frame(width: 88, height: 88)
                .background(playback.status.isPlaying ? Theme.thread : Theme.paper,
                            in: .rect(cornerRadius: 24, style: .continuous))
                .glassEffect(.regular.tint(Theme.thread.opacity(0.25)).interactive(), in: .rect(cornerRadius: 24))
                .animation(.easeInOut(duration: 0.25), value: playback.status.isPlaying)
                .contentShape(.rect)
            }
            .buttonStyle(TransportPressStyle())
            .accessibilityLabel(playback.status.isPlaying ? "Pause" : "Play")
            .sensoryFeedback(.impact(weight: .medium), trigger: playback.status.isPlaying)
            button("forward.end.fill", label: "Next") { playback.next() }
                .disabled(!playback.hasNext)
        }
    }

    private func button(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 24))
                .foregroundStyle(Theme.paper)
                .frame(width: 64, height: 64)
                .contentShape(.rect)
        }
        .buttonStyle(TransportPressStyle())
        .accessibilityLabel(label)
    }
}

private struct TransportPressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(isEnabled ? 1 : 0.35)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}
