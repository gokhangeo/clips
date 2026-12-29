import SwiftUI
import SwiftData
import AVKit
import QuickLook
import ClipsKit

enum ClipActions {
    @MainActor static func copy(_ clip: Clip) {
        let pasteboard = UIPasteboard.general
        switch clip.kind {
        case .link:
            if let url = clip.url { pasteboard.url = url } else { pasteboard.string = clip.text }
        case .image:
            if let url = clip.fileURL, let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) { pasteboard.image = image }
        case .gif, .video, .file:
            if let url = clip.fileURL, let data = try? Data(contentsOf: url) {
                pasteboard.setData(data, forPasteboardType: clip.contentType.isEmpty ? "public.data" : clip.contentType)
            }
        default:
            pasteboard.string = clip.text
        }
        Haptics.success()
    }
}

/// Klip detay ekranı. Karttan matchedGeometryEffect ile büyüyerek açılır.
struct ClipDetailView: View {
    @Bindable var clip: Clip
    let namespace: Namespace.ID
    let onClose: () -> Void
    let onTrash: () -> Void
    let onArchive: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Environment(AppModel.self) private var model
    @AppStorage(SettingsKey.funMode) private var funMode = true
    @Query(sort: \Folder.sortIndex) private var folders: [Folder]
    @State private var quickLookURL: URL?
    @State private var showContent = false
    @State private var newTag = ""
    @State private var dragOffset: CGFloat = 0
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Color(uiColor: .systemBackground)
                .opacity(showContent ? 1 : 0)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    preview
                        .matchedGeometryEffect(id: clip.id, in: namespace)
                        .padding(.horizontal)
                        .padding(.top, 56)

                    if showContent {
                        editor
                            .padding(.horizontal)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.bottom, 60)
            }
            .scrollDismissesKeyboard(.interactively)
            .offset(y: dragOffset)

            header
        }
        .gesture(
            DragGesture()
                .onChanged { value in if value.translation.height > 0 && !focused { dragOffset = value.translation.height } }
                .onEnded { value in
                    if value.translation.height > 140 { close() } else { withAnimation(.spring) { dragOffset = 0 } }
                }
        )
        .quickLookPreview($quickLookURL)
        .onAppear {
            withAnimation(.easeOut(duration: 0.3).delay(0.12)) { showContent = true }
        }
        .accessibilityAction(.escape) { close() }
    }

    private func close() {
        focused = false
        save()
        withAnimation(.easeOut(duration: 0.15)) { showContent = false }
        onClose()
    }

    private func save() {
        try? context.save()
    }

    // MARK: Üst çubuk

    private var header: some View {
        HStack {
            Button(action: close) {
                Image(systemName: "chevron.down")
                    .font(.headline)
                    .frame(width: 40, height: 40)
                    .background(.regularMaterial, in: Circle())
            }
            .accessibilityLabel(Text("Kapat"))
            Spacer()
            Button {
                clip.isPinned.toggle(); clip.touch(); save(); Haptics.tap()
            } label: {
                Image(systemName: clip.isPinned ? "pin.fill" : "pin")
                    .frame(width: 40, height: 40)
                    .background(.regularMaterial, in: Circle())
            }
            .accessibilityLabel(Text(clip.isPinned ? "Sabitlemeyi kaldır" : "Sabitle"))
            Button {
                clip.isFavorite.toggle(); clip.touch(); save(); Haptics.tap()
            } label: {
                Image(systemName: clip.isFavorite ? "star.fill" : "star")
                    .foregroundStyle(clip.isFavorite ? Color.yellow : Color.primary)
                    .symbolEffect(.bounce, value: clip.isFavorite)
                    .frame(width: 40, height: 40)
                    .background(.regularMaterial, in: Circle())
            }
            .accessibilityLabel(Text(clip.isFavorite ? "Favoriden çıkar" : "Favori"))
        }
        .padding(.horizontal)
        .padding(.top, 6)
        .opacity(showContent ? 1 : 0)
    }

    // MARK: Önizleme

    @ViewBuilder private var preview: some View {
        switch clip.kind {
        case .image:
            ThumbnailView(clip: clip, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .onTapGesture { quickLookURL = clip.fileURL }
        case .gif:
            if let url = clip.fileURL {
                GIFView(url: url)
                    .aspectRatio(CGFloat(max(clip.pixelWidth, 1)) / CGFloat(max(clip.pixelHeight, 1)), contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        case .video:
            if let url = clip.fileURL {
                VideoPlayer(player: AVPlayer(url: url))
                    .aspectRatio(CGFloat(max(clip.pixelWidth, 16)) / CGFloat(max(clip.pixelHeight, 9)), contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        case .file:
            Button { quickLookURL = clip.fileURL } label: {
                VStack(spacing: 10) {
                    ThumbnailView(clip: clip, contentMode: .fit)
                        .frame(maxHeight: 360)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Label(clip.pageCount > 0 ? String(localized: "\(clip.pageCount) sayfa · Quick Look ile aç") : String(localized: "Quick Look ile aç"),
                          systemImage: "eye")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
        case .link:
            VStack(alignment: .leading, spacing: 0) {
                if clip.thumbnailURL != nil {
                    ThumbnailView(clip: clip).frame(height: 200).frame(maxWidth: .infinity).clipped()
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if let icon = ImageCache.shared.image(at: clip.iconURL) {
                            Image(uiImage: icon).resizable().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        Text(clip.siteName).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Label(clip.linkKind.title, systemImage: clip.linkKind.symbol).font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(clip.displayTitle).font(.title3.bold())
                    if !clip.linkDescription.isEmpty {
                        Text(clip.linkDescription).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
                    }
                    if let url = clip.url {
                        Button { openURL(url) } label: {
                            Label("Bağlantıyı aç", systemImage: "safari").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .padding(.top, 6)
                    }
                }
                .padding(14)
            }
            .background(.background.secondary)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        default:
            textPreview
        }
    }

    private var textPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(clip.kind.title, systemImage: clip.kind.symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextEditor(text: Binding(get: { clip.text }, set: { clip.text = $0; clip.touch() }))
                .font(clip.kind == .code ? .system(.body, design: .monospaced) : .body)
                .frame(minHeight: 160)
                .scrollContentBackground(.hidden)
                .focused($focused)
            HStack {
                switch clip.kind {
                case .phone:
                    if let url = URL(string: "tel:" + clip.text.filter { "+0123456789".contains($0) }) {
                        Button { openURL(url) } label: { Label("Ara", systemImage: "phone.fill") }.buttonStyle(.borderedProminent)
                    }
                case .email:
                    if let url = URL(string: "mailto:" + clip.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                        Button { openURL(url) } label: { Label("E-posta yaz", systemImage: "envelope.fill") }.buttonStyle(.borderedProminent)
                    }
                case .address:
                    if let query = clip.text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                       let url = URL(string: "maps://?q=" + query) {
                        Button { openURL(url) } label: { Label("Haritada göster", systemImage: "map.fill") }.buttonStyle(.borderedProminent)
                    }
                default: EmptyView()
                }
            }
        }
        .padding(14)
        .background(clip.kind == .note && funMode ? AnyShapeStyle(Color(hex: "#FFF27A").opacity(0.35)) : AnyShapeStyle(.background.secondary),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: Düzenleme alanları

    private var editor: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Başlık").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                TextField("Başlık ekle", text: Binding(get: { clip.title }, set: { clip.title = $0; clip.touch() }))
                    .font(.title3.weight(.semibold))
                    .focused($focused)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Not").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                TextField("Not ekle", text: Binding(get: { clip.note }, set: { clip.note = $0; clip.touch() }), axis: .vertical)
                    .lineLimit(2...8)
                    .focused($focused)
            }

            tagsSection

            HStack(spacing: 10) {
                Menu {
                    ForEach(clip.kind.alternatives) { kind in
                        Button { ClipSaver(context: context).change(clip, to: kind) } label: { Label(kind.title, systemImage: kind.symbol) }
                    }
                } label: {
                    Label(clip.kind.title, systemImage: clip.kind.symbol)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityHint(Text("Yanlış tanınan klibin türünü değiştirir"))

                Menu {
                    Button { clip.folder = nil; clip.touch(); save() } label: { Label("Klasörsüz", systemImage: "tray") }
                    ForEach(folders) { folder in
                        Button { clip.folder = folder; clip.touch(); save() } label: { Label(folder.name, systemImage: folder.symbol) }
                    }
                } label: {
                    Label(clip.folder?.name ?? String(localized: "Klasöre taşı"), systemImage: clip.folder?.symbol ?? "folder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            actionBar

            infoSection
        }
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Etiketler").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            FlowLayout {
                ForEach(clip.tags, id: \.self) { tag in
                    Button {
                        withAnimation(.spring) { clip.tags.removeAll { $0 == tag } }
                        clip.touch()
                    } label: {
                        HStack(spacing: 4) {
                            Text("#" + tag)
                            Image(systemName: "xmark").font(.caption2)
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Etiketi kaldır: \(tag)"))
                }
                TextField("+ etiket", text: $newTag)
                    .font(.caption)
                    .frame(width: 90)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.quaternary, in: Capsule())
                    .textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .focused($focused)
                    .onSubmit(addTag)
            }
        }
    }

    private func addTag() {
        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard !tag.isEmpty, !clip.tags.contains(tag) else { newTag = ""; return }
        withAnimation(.spring) { clip.tags.append(tag) }
        clip.touch()
        newTag = ""
        save()
    }

    private var actionBar: some View {
        HStack(spacing: 0) {
            actionButton("Kopyala", "doc.on.doc") {
                ClipActions.copy(clip)
                model.show(.init(message: String(localized: "Kopyalandı"), symbol: "doc.on.doc"))
            }
            shareButton
            if let url = clip.fileURL, clip.kind != .link {
                actionButton("Quick Look", "eye") { quickLookURL = url }
            }
            actionButton("Arşivle", "archivebox") { save(); onArchive() }
            actionButton("Sil", "trash", role: .destructive) { save(); onTrash() }
        }
        .padding(.vertical, 10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder private var shareButton: some View {
        Group {
            if let url = clip.fileURL, clip.kind != .link {
                ShareLink(item: url) { actionLabel("Paylaş", "square.and.arrow.up") }
            } else if let url = clip.url {
                ShareLink(item: url) { actionLabel("Paylaş", "square.and.arrow.up") }
            } else {
                ShareLink(item: clip.text) { actionLabel("Paylaş", "square.and.arrow.up") }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func actionButton(_ title: LocalizedStringKey, _ symbol: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) { actionLabel(title, symbol) }
            .buttonStyle(.plain)
            .foregroundStyle(role == .destructive ? Color.red : Color.primary)
            .frame(maxWidth: .infinity)
    }

    private func actionLabel(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3)
            Text(title).font(.caption2)
        }
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Bilgi").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            infoRow("Eklendi", clip.createdAt.formatted(date: .abbreviated, time: .shortened))
            if clip.byteSize > 0 { infoRow("Boyut", clip.byteSize.byteText) }
            if clip.pixelWidth > 0 { infoRow("Çözünürlük", "\(clip.pixelWidth) × \(clip.pixelHeight)") }
            if clip.duration > 0 { infoRow("Süre", clip.duration.durationText) }
            if clip.pageCount > 0 { infoRow("Sayfa", "\(clip.pageCount)") }
            if !clip.urlString.isEmpty { infoRow("Adres", clip.urlString) }
            ForEach(clip.exif.sorted(by: { $0.key < $1.key }), id: \.key) { item in
                infoRow(LocalizedStringKey(item.key), item.value)
            }
        }
        .font(.footnote)
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func infoRow(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }
}
