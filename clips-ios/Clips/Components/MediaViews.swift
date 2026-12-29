import SwiftUI
import UIKit
import ImageIO
import ClipsKit

/// Küçük resimler için basit bellek önbelleği.
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSURL, UIImage>()

    func image(at url: URL?) -> UIImage? {
        guard let url else { return nil }
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        guard let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) else { return nil }
        cache.setObject(image, forKey: url as NSURL)
        return image
    }
}

/// Klibin küçük resmi (yoksa tür simgesi).
struct ThumbnailView: View {
    let clip: Clip
    var contentMode: ContentMode = .fill

    var body: some View {
        if let image = ImageCache.shared.image(at: clip.thumbnailURL) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
                .accessibilityHidden(true)
        } else {
            ZStack {
                Rectangle().fill(.quaternary)
                Image(systemName: clip.kind == .link ? clip.linkKind.symbol : clip.kind.symbol)
                    .font(.title)
                    .foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
        }
    }
}

/// Hareketli GIF gösterimi.
struct GIFView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.image = GIFView.animatedImage(url: url)
        return view
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {}

    static func animatedImage(url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return UIImage(contentsOfFile: url.path(percentEncoded: false)) }
        var frames: [UIImage] = []
        var total: Double = 0
        let options: [CFString: Any] = [kCGImageSourceThumbnailMaxPixelSize: 700, kCGImageSourceCreateThumbnailFromImageAlways: true]
        for index in 0..<min(count, 300) {
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { continue }
            frames.append(UIImage(cgImage: cg))
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            total += delay < 0.02 ? 0.1 : delay
        }
        return UIImage.animatedImage(with: frames, duration: total)
    }
}

/// Konfeti / parıltı patlaması.
struct ConfettiView: View {
    let token: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var particles: [Particle] = []
    @State private var start = Date.distantPast

    struct Particle: Identifiable {
        let id = UUID()
        var angle: Double
        var speed: Double
        var spin: Double
        var color: Color
        var size: CGFloat
        var isStar: Bool
    }

    var body: some View {
        TimelineView(.animation(paused: particles.isEmpty)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t < 1.6 else { return }
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.42)
                for p in particles {
                    let x = origin.x + cos(p.angle) * p.speed * t
                    let y = origin.y + sin(p.angle) * p.speed * t + 380 * t * t
                    var ctx = context
                    ctx.opacity = max(0, 1 - t / 1.6)
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .degrees(p.spin * t * 360))
                    let rect = CGRect(x: -p.size / 2, y: -p.size / 2, width: p.size, height: p.size * (p.isStar ? 1 : 0.5))
                    if p.isStar {
                        ctx.fill(Path(ellipseIn: rect), with: .color(p.color))
                    } else {
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(p.color))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: token) { _, _ in burst() }
    }

    private func burst() {
        let count = reduceMotion ? 0 : 46
        let palette: [Color] = [.purple, .blue, .pink, .yellow, .mint, .orange, .white]
        particles = (0..<count).map { _ in
            Particle(angle: Double.random(in: -Double.pi ... 0),
                     speed: Double.random(in: 160...420),
                     spin: Double.random(in: -2...2),
                     color: palette.randomElement() ?? .purple,
                     size: CGFloat.random(in: 6...11),
                     isStar: Bool.random())
        }
        start = Date()
        Task {
            try? await Task.sleep(for: .seconds(1.7))
            particles = []
        }
    }
}

/// Alttan kayan kısa bildirim.
struct ToastView: View {
    let toast: AppModel.Toast

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: toast.symbol)
                .symbolEffect(.bounce, value: toast.id)
                .foregroundStyle(toast.isWarning ? Color.orange : Color.accentColor)
            Text(toast.message)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Boş durum ekranı: sevimli, hareketli SF Symbol.
struct EmptyStateView: View {
    let symbol: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .symbolEffect(.bounce, options: .repeat(reduceMotion ? 0 : 3).speed(0.6), value: animate)
                .rotationEffect(.degrees(animate && !reduceMotion ? -8 : 0))
                .animation(reduceMotion ? nil : .easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: animate)
            Text(title).font(.title3.bold())
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .onAppear { animate = true }
        .accessibilityElement(children: .combine)
    }
}

/// Etiketler için akan yerleşim.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(maxX, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

extension Double {
    /// 75 -> "1:15"
    var durationText: String {
        let total = Int(self.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

extension Int {
    var byteText: String {
        ByteCountFormatter.string(fromByteCount: Int64(self), countStyle: .file)
    }
}
