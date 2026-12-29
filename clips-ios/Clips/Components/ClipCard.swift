import SwiftUI
import ClipsKit

/// Izgara kartı. "Eğlence modu" açıkken türe göre nesne görünümü alır:
/// makale = gazete kupürü, bağlantı = posta kartı, kod = terminal, video = film şeridi,
/// müzik = plak kılıfı, alışveriş = fiş, not = sarı yapışkan not.
struct ClipCard: View {
    let clip: Clip
    let funMode: Bool
    var compact = false

    enum Style {
        case newspaper, postcard, terminal, filmStrip, vinyl, receipt, sticky, plain
    }

    var style: Style {
        guard funMode else { return .plain }
        switch clip.kind {
        case .note: return .sticky
        case .code: return .terminal
        case .video: return .filmStrip
        case .link:
            switch clip.linkKind {
            case .article: return .newspaper
            case .music: return .vinyl
            case .shopping: return .receipt
            case .video: return .filmStrip
            default: return .postcard
            }
        default: return .plain
        }
    }

    var body: some View {
        content
            .overlay(alignment: .topTrailing) { badges }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var content: some View {
        switch style {
        case .newspaper: NewspaperCard(clip: clip)
        case .postcard: PostcardCard(clip: clip)
        case .terminal: TerminalCard(clip: clip)
        case .filmStrip: FilmStripCard(clip: clip)
        case .vinyl: VinylCard(clip: clip)
        case .receipt: ReceiptCard(clip: clip)
        case .sticky: StickyNoteCard(clip: clip)
        case .plain: PlainCard(clip: clip)
        }
    }

    @ViewBuilder private var badges: some View {
        HStack(spacing: 4) {
            if clip.isPinned { Image(systemName: "pin.fill") }
            if clip.isFavorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
        }
        .font(.caption2.weight(.bold))
        .padding(6)
        .foregroundStyle(.white)
        .shadow(radius: 2)
    }

    private var accessibilityText: String {
        var parts = [clip.kind == .link ? clip.linkKind.title : clip.kind.title, clip.displayTitle]
        if clip.isPinned { parts.append(String(localized: "Sabitlendi")) }
        if clip.isFavorite { parts.append(String(localized: "Favori")) }
        return parts.joined(separator: ", ")
    }
}

// MARK: Ortak

private struct CardShell<Content: View>: View {
    var background: AnyShapeStyle = AnyShapeStyle(.background.secondary)
    var radius: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(background, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
    }
}

private struct KindLabel: View {
    let clip: Clip
    var body: some View {
        Label(clip.kind == .link ? clip.linkKind.title : clip.kind.title,
              systemImage: clip.kind == .link ? clip.linkKind.symbol : clip.kind.symbol)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }
}

/// Düz kart (resim, GIF, dosya, telefon, e-posta, adres, metin).
struct PlainCard: View {
    let clip: Clip

    var body: some View {
        CardShell {
            VStack(alignment: .leading, spacing: 0) {
                switch clip.kind {
                case .image, .gif, .video, .file, .link:
                    preview
                        .frame(height: 112)
                        .frame(maxWidth: .infinity)
                        .clipped()
                    VStack(alignment: .leading, spacing: 4) {
                        Text(clip.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(2)
                        HStack {
                            KindLabel(clip: clip)
                            Spacer()
                            Text(meta).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                default:
                    VStack(alignment: .leading, spacing: 8) {
                        KindLabel(clip: clip)
                        Text(clip.text)
                            .font(.callout)
                            .lineLimit(6)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                }
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if clip.kind == .gif, let url = clip.fileURL {
            GIFView(url: url)
        } else {
            ThumbnailView(clip: clip)
        }
    }

    private var meta: String {
        switch clip.kind {
        case .image, .gif: clip.pixelWidth > 0 ? "\(clip.pixelWidth)×\(clip.pixelHeight)" : clip.byteSize.byteText
        case .video: clip.duration.durationText
        case .file: clip.pageCount > 0 ? String(localized: "\(clip.pageCount) sayfa") : clip.byteSize.byteText
        default: clip.siteName
        }
    }
}

/// Sarı yapışkan not.
struct StickyNoteCard: View {
    let clip: Clip
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(clip.text)
                .font(.system(.callout, design: .rounded))
                .foregroundStyle(Color.black.opacity(0.8))
                .lineLimit(7)
            Spacer(minLength: 0)
        }
        .padding(14)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(
            LinearGradient(colors: [Color(hex: "#FFF27A"), Color(hex: "#FFE14D")], startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.45)).frame(width: 54, height: 16).rotationEffect(.degrees(-3)).offset(y: -6)
        }
        .rotationEffect(.degrees(-1.2))
        .shadow(color: .black.opacity(0.15), radius: 6, x: 2, y: 5)
    }
}

/// Terminal penceresi.
struct TerminalCard: View {
    let clip: Clip
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(Color.red).frame(width: 8, height: 8)
                Circle().fill(Color.yellow).frame(width: 8, height: 8)
                Circle().fill(Color.green).frame(width: 8, height: 8)
                Spacer()
                Text(clip.title.isEmpty ? "zsh" : clip.title).font(.caption2.monospaced()).foregroundStyle(.gray).lineLimit(1)
            }
            .padding(8)
            .background(Color(hex: "#2A2D34"))
            Text(clip.text)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(Color(hex: "#7CFC9A"))
                .lineLimit(8)
                .padding(10)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(Color(hex: "#16181D"))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
    }
}

/// Film şeridi (video ve video bağlantıları).
struct FilmStripCard: View {
    let clip: Clip
    var body: some View {
        VStack(spacing: 0) {
            holes
            ZStack(alignment: .bottomTrailing) {
                ThumbnailView(clip: clip).frame(height: 104).frame(maxWidth: .infinity).clipped()
                Image(systemName: "play.circle.fill").font(.title).foregroundStyle(.white.opacity(0.9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if clip.duration > 0 {
                    Text(clip.duration.durationText).font(.caption2.monospacedDigit().bold())
                        .padding(4).background(.black.opacity(0.6), in: Capsule()).foregroundStyle(.white).padding(6)
                }
            }
            .frame(height: 104)
            holes
            Text(clip.displayTitle).font(.caption.weight(.semibold)).foregroundStyle(.white).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.bottom, 8)
        }
        .background(Color(hex: "#111111"))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
    }

    private var holes: some View {
        HStack(spacing: 7) {
            ForEach(0..<9, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.85)).frame(width: 9, height: 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
    }
}

/// Plak kılıfı (müzik bağlantıları).
struct VinylCard: View {
    let clip: Clip
    var body: some View {
        ZStack(alignment: .leading) {
            Circle()
                .fill(RadialGradient(colors: [Color(hex: "#333"), .black], center: .center, startRadius: 4, endRadius: 70))
                .overlay(Circle().stroke(Color.white.opacity(0.08), lineWidth: 1).padding(14))
                .overlay(Circle().stroke(Color.white.opacity(0.06), lineWidth: 1).padding(28))
                .overlay(Circle().fill(Color.accentColor).frame(width: 26, height: 26))
                .frame(width: 130, height: 130)
                .offset(x: 46)
            VStack(alignment: .leading, spacing: 0) {
                ThumbnailView(clip: clip).frame(width: 118, height: 118).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(clip.displayTitle).font(.caption.weight(.semibold)).lineLimit(2).padding(.top, 6)
            }
            .padding(8)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 6))
            .shadow(color: .black.opacity(0.2), radius: 6, x: 3, y: 3)
        }
        .frame(maxWidth: .infinity, minHeight: 170, alignment: .leading)
    }
}

/// Fiş (alışveriş bağlantıları).
struct ReceiptCard: View {
    let clip: Clip
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(clip.siteName.uppercased()).font(.system(.caption, design: .monospaced).bold())
                .frame(maxWidth: .infinity)
            Text(String(repeating: "- ", count: 14)).font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
            Text(clip.displayTitle).font(.system(.caption, design: .monospaced)).lineLimit(3)
            Text(String(repeating: "- ", count: 14)).font(.system(.caption2, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
            HStack {
                Text("TOPLAM").font(.system(.caption2, design: .monospaced).bold())
                Spacer()
                Image(systemName: "cart.fill").font(.caption2)
            }
            Spacer(minLength: 0)
            Image(systemName: "barcode").font(.title2).frame(maxWidth: .infinity)
        }
        .foregroundStyle(Color.black.opacity(0.8))
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .background(Color(hex: "#FBFAF5"))
        .mask(ZigZagShape())
        .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
    }
}

private struct ZigZagShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let tooth: CGFloat = 8
        path.move(to: .zero)
        path.addLine(to: CGPoint(x: rect.maxX, y: 0))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - tooth))
        var x = rect.maxX
        var down = true
        while x > 0 {
            x -= tooth
            path.addLine(to: CGPoint(x: max(x, 0), y: down ? rect.maxY : rect.maxY - tooth))
            down.toggle()
        }
        path.closeSubpath()
        return path
    }
}

/// Gazete kupürü (makaleler).
struct NewspaperCard: View {
    let clip: Clip
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(clip.siteName.uppercased()).font(.system(size: 10, weight: .heavy, design: .serif)).tracking(1.5)
            Rectangle().fill(Color.black.opacity(0.7)).frame(height: 1)
            Text(clip.displayTitle).font(.system(.subheadline, design: .serif).weight(.bold)).lineLimit(3)
            if clip.thumbnailURL != nil {
                ThumbnailView(clip: clip).frame(height: 56).frame(maxWidth: .infinity).clipped().grayscale(1)
            }
            Text(clip.linkDescription).font(.system(.caption2, design: .serif)).lineLimit(3).foregroundStyle(Color.black.opacity(0.65))
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.black.opacity(0.85))
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 160, alignment: .topLeading)
        .background(Color(hex: "#F1EBDD"))
        .clipShape(TornEdgeShape())
        .rotationEffect(.degrees(0.8))
        .shadow(color: .black.opacity(0.15), radius: 5, y: 3)
    }
}

private struct TornEdgeShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        var x: CGFloat = 0
        var i = 0
        while x < rect.maxX {
            x += 6
            path.addLine(to: CGPoint(x: min(x, rect.maxX), y: i % 2 == 0 ? 2 : 0))
            i += 1
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        x = rect.maxX
        while x > 0 {
            x -= 7
            path.addLine(to: CGPoint(x: max(x, 0), y: rect.maxY - (i % 3 == 0 ? 3 : 0)))
            i += 1
        }
        path.closeSubpath()
        return path
    }
}

/// Posta kartı (diğer bağlantılar).
struct PostcardCard: View {
    let clip: Clip
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ThumbnailView(clip: clip)
                .frame(height: 96)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(alignment: .topTrailing) { stamp }
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(clip.displayTitle).font(.system(.caption, design: .serif).weight(.semibold)).lineLimit(2)
                    Text(clip.siteName).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Rectangle().fill(.secondary.opacity(0.4)).frame(width: 1, height: 34)
                VStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { _ in Rectangle().fill(.secondary.opacity(0.35)).frame(width: 34, height: 1) }
                }
                .padding(.top, 6)
            }
            .padding(10)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundStyle(.secondary.opacity(0.3)).padding(3))
        .rotationEffect(.degrees(-0.6))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 4)
    }

    private var stamp: some View {
        Group {
            if let icon = ImageCache.shared.image(at: clip.iconURL) {
                Image(uiImage: icon).resizable().scaledToFit().padding(3)
            } else {
                Image(systemName: clip.linkKind.symbol).font(.caption).padding(6)
            }
        }
        .frame(width: 30, height: 34)
        .background(Color.white)
        .overlay(Rectangle().strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [2, 2])).foregroundStyle(Color.gray.opacity(0.5)))
        .padding(6)
    }
}

/// Liste satırı.
struct ClipRow: View {
    let clip: Clip
    var body: some View {
        HStack(spacing: 12) {
            ThumbnailView(clip: clip)
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(clip.displayTitle).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Text(clip.createdAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                HStack(spacing: 3) {
                    if clip.isPinned { Image(systemName: "pin.fill") }
                    if clip.isFavorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                }.font(.caption2)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        switch clip.kind {
        case .link: clip.siteName.isEmpty ? clip.urlString : clip.siteName
        case .image, .gif, .video, .file: clip.kind.title + (clip.byteSize > 0 ? " · " + clip.byteSize.byteText : "")
        default: clip.text
        }
    }
}
