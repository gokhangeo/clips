import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ClipsKit

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(filter: #Predicate<Clip> { !$0.isTrashed && !$0.isArchived && !$0.isHidden },
           sort: \Clip.createdAt, order: .reverse)
    private var clips: [Clip]

    @AppStorage(SettingsKey.layout) private var layoutRaw = LayoutMode.grid.rawValue
    @AppStorage(SettingsKey.sort) private var sortRaw = SortMode.newest.rawValue
    @AppStorage(SettingsKey.funMode) private var funMode = true

    @State private var searchText = ""
    @State private var selected: Clip?
    @State private var crumpling: Set<UUID> = []
    @State private var stamping: Set<UUID> = []
    @State private var staggerToken = 0
    @State private var route: Route?
    @Namespace private var namespace

    enum Route: String, Identifiable {
        case settings, calendar, folders, logbook, hidden, trash, setup, stats
        var id: String { rawValue }
    }

    private var layout: LayoutMode { LayoutMode(rawValue: layoutRaw) ?? .grid }
    private var sort: SortMode { SortMode(rawValue: sortRaw) ?? .newest }

    private var filtered: [Clip] {
        let filter = SearchFilter(searchText)
        var result = clips.filter { model.selectedCategory.matches(kind: $0.kind, isFavorite: $0.isFavorite) }
        if !filter.isEmpty { result = result.filter(filter.matches) }
        switch sort {
        case .newest: break
        case .oldest: result.reverse()
        case .type: result.sort { ($0.kindRaw, $1.createdAt) < ($1.kindRaw, $0.createdAt) }
        }
        // Sabitlenenler her zaman üstte.
        return result.filter(\.isPinned) + result.filter { !$0.isPinned }
    }

    private func count(for category: ClipCategory) -> Int {
        clips.filter { category.matches(kind: $0.kind, isFavorite: $0.isFavorite) }.count
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14, pinnedViews: [.sectionHeaders]) {
                        Section {
                            if filtered.isEmpty {
                                emptyState
                            } else if layout == .grid {
                                grid
                            } else {
                                list
                            }
                        } header: {
                            chips
                        }
                    }
                    .padding(.bottom, 120)
                }
                .scrollDismissesKeyboard(.interactively)

                AddButton { model.showComposer = true }
                    .padding(.bottom, 18)
            }
            .navigationTitle("Clips")
            .searchable(text: $searchText, isPresented: $model.searchActivated,
                        prompt: Text("Ara · type:link tag:iş"))
            .toolbar { toolbar }
            .sheet(isPresented: $model.showComposer) { ComposerView() }
            .sheet(item: $route) { route in destination(route) }
            .onChange(of: model.selectedCategory) { _, _ in staggerToken += 1 }
            .onChange(of: model.openClipID) { _, id in
                guard let id, let clip = clips.first(where: { $0.id == id }) else { return }
                open(clip)
                model.openClipID = nil
            }
        }
        .overlay {
            if let clip = selected {
                ClipDetailView(clip: clip, namespace: namespace) {
                    withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.86)) {
                        selected = nil
                    }
                } onTrash: {
                    let target = clip
                    withAnimation(.spring(response: 0.4)) { selected = nil }
                    Task {
                        try? await Task.sleep(for: .seconds(0.35))
                        trash(target)
                    }
                } onArchive: {
                    let target = clip
                    withAnimation(.spring(response: 0.4)) { selected = nil }
                    Task {
                        try? await Task.sleep(for: .seconds(0.35))
                        archive(target)
                    }
                }
                .transition(.opacity)
                .zIndex(2)
            }
        }
    }

    // MARK: Parçalar

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ClipCategory.allCases) { category in
                    CategoryChip(category: category,
                                 count: count(for: category),
                                 isSelected: model.selectedCategory == category,
                                 bumpToken: model.bumpedCategory == category ? model.bumpToken : 0) {
                        Haptics.tap()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            model.selectedCategory = category
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 14)], spacing: 16) {
            ForEach(Array(filtered.enumerated()), id: \.element.id) { index, clip in
                cardCell(clip, index: index)
            }
        }
        .padding(.horizontal)
        .id(staggerToken)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.72), value: filtered.map(\.id))
    }

    @ViewBuilder
    private func cardCell(_ clip: Clip, index: Int) -> some View {
        let isSelected = selected?.id == clip.id
        ClipCard(clip: clip, funMode: funMode)
            .matchedGeometryEffect(id: clip.id, in: namespace, isSource: !isSelected)
            .opacity(isSelected ? 0 : 1)
            .modifier(CrumpleEffect(active: crumpling.contains(clip.id), reduceMotion: reduceMotion))
            .overlay { if stamping.contains(clip.id) { StampView(reduceMotion: reduceMotion) } }
            .modifier(StaggerIn(index: index, token: staggerToken, reduceMotion: reduceMotion))
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: .top).combined(with: .scale(scale: 0.6)).combined(with: .opacity),
                removal: .opacity))
            .contentShape(Rectangle())
            .onTapGesture { open(clip) }
            .contextMenu { actions(for: clip) }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text("Sil")) { trash(clip) }
            .accessibilityAction(named: Text("Favori")) { toggleFavorite(clip) }
    }

    private var list: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(filtered.enumerated()), id: \.element.id) { index, clip in
                ClipRow(clip: clip)
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                    .background(Color(uiColor: .systemBackground).opacity(0.001))
                    .modifier(CrumpleEffect(active: crumpling.contains(clip.id), reduceMotion: reduceMotion))
                    .overlay { if stamping.contains(clip.id) { StampView(reduceMotion: reduceMotion) } }
                    .modifier(StaggerIn(index: index, token: staggerToken, reduceMotion: reduceMotion))
                    .contentShape(Rectangle())
                    .onTapGesture { open(clip) }
                    .contextMenu { actions(for: clip) }
                    .modifier(SwipeRow(
                        leading: [
                            .init(title: clip.isPinned ? "Sabitlemeyi kaldır" : "Sabitle", symbol: "pin.fill", tint: .orange) { togglePin(clip) },
                            .init(title: clip.isFavorite ? "Favoriden çıkar" : "Favori", symbol: "star.fill", tint: .yellow) { toggleFavorite(clip) }
                        ],
                        trailing: [
                            .init(title: "Sil", symbol: "trash.fill", tint: .red) { trash(clip) },
                            .init(title: "Arşivle", symbol: "archivebox.fill", tint: .indigo) { archive(clip) }
                        ]))
                Divider().padding(.leading, 80)
            }
        }
        .id(staggerToken)
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75), value: filtered.map(\.id))
    }

    @ViewBuilder
    private var emptyState: some View {
        if !searchText.isEmpty {
            EmptyStateView(symbol: "magnifyingglass", title: "Sonuç yok", message: "Başka bir kelime ya da type:, tag: kısayollarını deneyin.")
        } else if model.selectedCategory == .favorites {
            EmptyStateView(symbol: "star", title: "Henüz favori yok", message: "Bir klibi uzun basıp yıldızlayın.")
        } else if clips.isEmpty {
            VStack(spacing: 0) {
                EmptyStateView(symbol: "paperclip", title: "Clips'e hoş geldiniz", message: "Bir şey kopyalayın ve aşağıdaki Yapıştır düğmesine basın ya da herhangi bir uygulamada Paylaş > Clips'i seçin.")
                PasteButton(supportedContentTypes: Self.pasteTypes) { providers in
                    let boxes = providers.map(ProviderBox.init)
                    Task { @MainActor in AppModel.shared.savePasted(boxes) }
                }
                .buttonBorderShape(.capsule)
                .labelStyle(.titleAndIcon)
                .frame(maxWidth: .infinity)
                Button("Kurulum rehberini aç") { route = .setup }
                    .padding(.top, 16)
            }
        } else {
            EmptyStateView(symbol: model.selectedCategory.symbol, title: "Bu bölüm boş", message: "Bu türde kaydedilmiş klip yok.")
        }
    }

    static let pasteTypes: [UTType] = [.gif, .movie, .pdf, .image, .fileURL, .url, .plainText, .text, .data]

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            PasteButton(supportedContentTypes: Self.pasteTypes) { providers in
                let boxes = providers.map(ProviderBox.init)
                Task { @MainActor in AppModel.shared.savePasted(boxes) }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.circle)
            .accessibilityLabel(Text("Panodan yapıştır"))
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                withAnimation(.spring(response: 0.35)) {
                    layoutRaw = (layout == .grid ? LayoutMode.list : .grid).rawValue
                }
            } label: {
                Image(systemName: layout == .grid ? "list.bullet" : "square.grid.2x2")
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(Text(layout == .grid ? "Liste görünümü" : "Izgara görünümü"))

            Menu {
                Picker(selection: $sortRaw) {
                    ForEach(SortMode.allCases) { mode in Text(mode.title).tag(mode.rawValue) }
                } label: { Label("Sırala", systemImage: "arrow.up.arrow.down") }
                Divider()
                Button { route = .calendar } label: { Label("Takvim", systemImage: "calendar") }
                Button { route = .folders } label: { Label("Klasörler", systemImage: "folder") }
                Button { route = .logbook } label: { Label("Arşiv (Logbook)", systemImage: "archivebox") }
                Button { route = .hidden } label: { Label("Gizli", systemImage: "lock.fill") }
                Button { route = .trash } label: { Label("Çöp Kutusu", systemImage: "trash") }
                Divider()
                Button { route = .stats } label: { Label("İstatistikler", systemImage: "chart.bar.xaxis") }
                Button { route = .setup } label: { Label("Kurulum", systemImage: "wand.and.stars") }
                Button { route = .settings } label: { Label("Ayarlar", systemImage: "gearshape") }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel(Text("Menü"))
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .settings: SettingsView()
        case .calendar: CalendarView()
        case .folders: FoldersView()
        case .logbook: LogbookView(mode: .archive)
        case .hidden: HiddenGate()
        case .trash: LogbookView(mode: .trash)
        case .setup: SetupGuideView(isOnboarding: false)
        case .stats: NavigationStack { StatsView() }
        }
    }

    @ViewBuilder
    private func actions(for clip: Clip) -> some View {
        Button { open(clip) } label: { Label("Aç", systemImage: "arrow.up.left.and.arrow.down.right") }
        Button { ClipActions.copy(clip); model.show(.init(message: String(localized: "Kopyalandı"), symbol: "doc.on.doc")) } label: {
            Label("Kopyala", systemImage: "doc.on.doc")
        }
        Button { togglePin(clip) } label: { Label(clip.isPinned ? "Sabitlemeyi kaldır" : "Sabitle", systemImage: "pin") }
        Button { toggleFavorite(clip) } label: { Label(clip.isFavorite ? "Favoriden çıkar" : "Favori", systemImage: "star") }
        Menu {
            ForEach(clip.kind.alternatives) { kind in
                Button { ClipSaver(context: context).change(clip, to: kind) } label: { Label(kind.title, systemImage: kind.symbol) }
            }
        } label: { Label("Türü değiştir", systemImage: "arrow.triangle.2.circlepath") }
        Button { archive(clip) } label: { Label("Arşivle", systemImage: "archivebox") }
        Button { hide(clip) } label: { Label("Gizle", systemImage: "lock") }
        Button(role: .destructive) { trash(clip) } label: { Label("Çöpe at", systemImage: "trash") }
    }

    // MARK: Eylemler

    private func open(_ clip: Clip) {
        Haptics.tap()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.84)) {
            selected = clip
        }
    }

    private func togglePin(_ clip: Clip) {
        withAnimation(.spring) { clip.isPinned.toggle() }
        clip.modifiedAt = Date()
        clip.isEdited = true
        try? context.save()
        Haptics.tap()
    }

    private func toggleFavorite(_ clip: Clip) {
        withAnimation(.spring) { clip.isFavorite.toggle() }
        clip.isEdited = true
        try? context.save()
        Haptics.tap()
    }

    /// Kart buruşur, küçülüp aşağı (çöpe) düşer.
    private func trash(_ clip: Clip) {
        let id = clip.id
        Haptics.warning()
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeIn(duration: 0.45)) { _ = crumpling.insert(id) }
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.16 : 0.46))
            clip.isTrashed = true
            clip.trashedAt = Date()
            try? context.save()
            crumpling.remove(id)
            model.show(.init(message: String(localized: "Çöp kutusuna taşındı"), symbol: "trash"))
        }
    }

    private func hide(_ clip: Clip) {
        Haptics.success()
        withAnimation(.easeOut) { clip.isHidden = true; clip.isPinned = false }
        try? context.save()
        model.show(.init(message: String(localized: "Gizli bölüme taşındı"), symbol: "lock.fill"))
    }

    /// Kartın üzerine "ARŞİV" mührü basılır, sonra kart Logbook'a gider.
    private func archive(_ clip: Clip) {
        let id = clip.id
        Haptics.success()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { _ = stamping.insert(id) }
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.2 : 0.75))
            withAnimation(.easeOut) {
                clip.isArchived = true
                clip.isEdited = true
            }
            try? context.save()
            stamping.remove(id)
            model.show(.init(message: String(localized: "Arşive kaldırıldı"), symbol: "archivebox.fill"))
        }
    }
}

// MARK: - Kategori çipi

struct CategoryChip: View {
    let category: ClipCategory
    let count: Int
    let isSelected: Bool
    let bumpToken: Int
    let action: () -> Void
    @State private var bump = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: category.symbol).font(.caption.weight(.bold))
                Text(category.title).font(.subheadline.weight(.semibold))
                Text("\(count)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .contentTransition(.numericText(value: Double(count)))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isSelected ? Color.white.opacity(0.25) : Color.secondary.opacity(0.15), in: Capsule())
                    .scaleEffect(bump ? 1.45 : 1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background {
                Capsule().fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.background.secondary))
            }
        }
        .buttonStyle(.plain)
        .background(GeometryReader { proxy in
            Color.clear.preference(key: ChipFrameKey.self, value: [category: proxy.frame(in: .global)])
        })
        .accessibilityLabel(Text("\(category.title), \(count) klip"))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .onChange(of: bumpToken) { _, token in
            guard token > 0, !reduceMotion else { return }
            withAnimation(.spring(response: 0.22, dampingFraction: 0.35)) { bump = true }
            Task {
                try? await Task.sleep(for: .seconds(0.25))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { bump = false }
            }
        }
        .animation(.spring(response: 0.35), value: count)
    }
}

// MARK: - Yüzen + düğmesi (nefes alır gibi)

struct AddButton: View {
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 70, height: 70)
                .background(Circle().fill(Color.accentColor.gradient))
                .shadow(color: Color.accentColor.opacity(0.45), radius: breathe ? 18 : 10, y: 8)
                .scaleEffect(breathe ? 1.06 : 0.97)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Yeni klip ekle"))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

// MARK: - Animasyon parçaları

/// Kategori değişiminde öğelerin sırayla belirmesi.
struct StaggerIn: ViewModifier {
    let index: Int
    let token: Int
    let reduceMotion: Bool
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .opacity(visible || reduceMotion ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 18)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8).delay(Double(min(index, 14)) * 0.035)) {
                    visible = true
                }
            }
    }
}

/// Silmede kartın buruşup çöpe gitmesi.
struct CrumpleEffect: ViewModifier {
    let active: Bool
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(active ? (reduceMotion ? 0.9 : 0.15) : 1, anchor: .bottom)
            .rotationEffect(.degrees(active && !reduceMotion ? 28 : 0))
            .rotation3DEffect(.degrees(active && !reduceMotion ? 50 : 0), axis: (x: 1, y: 0.3, z: 0))
            .blur(radius: active && !reduceMotion ? 2 : 0)
            .offset(y: active && !reduceMotion ? 260 : 0)
            .opacity(active ? 0 : 1)
    }
}

/// Arşivde basılan mühür.
struct StampView: View {
    let reduceMotion: Bool
    @State private var pressed = false

    var body: some View {
        Text("ARŞİV")
            .font(.system(size: 26, weight: .black, design: .rounded))
            .tracking(3)
            .foregroundStyle(Color.red.opacity(0.85))
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.red.opacity(0.85), lineWidth: 3))
            .rotationEffect(.degrees(-14))
            .scaleEffect(pressed || reduceMotion ? 1 : 2.4)
            .opacity(pressed || reduceMotion ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.45)) { pressed = true }
            }
            .accessibilityLabel(Text("Arşivlendi"))
    }
}

/// Liste satırı için kaydırma eylemleri (ScrollView içinde List olmadan).
struct SwipeRow: ViewModifier {
    struct Action: Identifiable {
        let id = UUID()
        let title: LocalizedStringKey
        let symbol: String
        let tint: Color
        let perform: () -> Void
    }

    let leading: [Action]
    let trailing: [Action]
    @State private var offset: CGFloat = 0
    @GestureState private var drag: CGFloat = 0
    private let width: CGFloat = 70

    func body(content: Content) -> some View {
        ZStack {
            HStack(spacing: 0) {
                ForEach(leading) { button($0) }
                Spacer()
                ForEach(trailing.reversed()) { button($0) }
            }
            content
                .background(Color(uiColor: .systemBackground))
                .offset(x: offset + drag)
                .gesture(
                    DragGesture(minimumDistance: 20)
                        .updating($drag) { value, state, _ in
                            if abs(value.translation.width) > abs(value.translation.height) { state = value.translation.width }
                        }
                        .onEnded { value in
                            let total = offset + value.translation.width
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                if total > width * 0.6 { offset = width * CGFloat(leading.count) }
                                else if total < -width * 0.6 { offset = -width * CGFloat(trailing.count) }
                                else { offset = 0 }
                            }
                        }
                )
        }
        .clipped()
        .accessibilityActions {
            ForEach(leading + trailing) { action in
                Button(action.title, action: action.perform)
            }
        }
    }

    private func button(_ action: Action) -> some View {
        Button {
            withAnimation(.spring(response: 0.3)) { offset = 0 }
            action.perform()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: action.symbol)
                Text(action.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(action.tint)
        }
        .buttonStyle(.plain)
    }
}
