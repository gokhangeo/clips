import SwiftUI
import SwiftData
import ClipsKit

/// Klasörler: renk + SF Symbol ikon.
struct FoldersView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Folder.sortIndex) private var folders: [Folder]
    @State private var editing: Folder?
    @State private var creating = false

    var body: some View {
        NavigationStack {
            List {
                if folders.isEmpty {
                    EmptyStateView(symbol: "folder.badge.plus", title: "Klasör yok", message: "Kliplerinizi düzenlemek için bir klasör oluşturun.")
                        .listRowBackground(Color.clear)
                }
                ForEach(folders) { folder in
                    NavigationLink {
                        FolderClipsView(folder: folder)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: folder.symbol)
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(Color(hex: folder.colorHex), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            Text(folder.name).font(.body.weight(.semibold))
                            Spacer()
                            Text("\((folder.clips ?? []).filter { !$0.isTrashed && !$0.isHidden }.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { context.delete(folder); try? context.save() } label: { Label("Sil", systemImage: "trash") }
                        Button { editing = folder } label: { Label("Düzenle", systemImage: "pencil") }.tint(.orange)
                    }
                }
                .onMove { from, to in
                    var list = folders
                    list.move(fromOffsets: from, toOffset: to)
                    for (index, folder) in list.enumerated() { folder.sortIndex = index }
                    try? context.save()
                }
            }
            .navigationTitle("Klasörler")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = true } label: { Image(systemName: "plus") }.accessibilityLabel(Text("Yeni klasör"))
                }
                ToolbarItem(placement: .topBarLeading) { EditButton() }
            }
            .sheet(isPresented: $creating) { FolderEditor(folder: nil, nextIndex: folders.count) }
            .sheet(item: $editing) { folder in FolderEditor(folder: folder, nextIndex: folders.count) }
        }
    }
}

struct FolderEditor: View {
    let folder: Folder?
    let nextIndex: Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var color = Folder.palette[0]
    @State private var symbol = Folder.symbols[0]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        Image(systemName: symbol)
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 84, height: 84)
                            .background(Color(hex: color), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .contentTransition(.symbolEffect(.replace))
                            .animation(.spring, value: color)
                        Spacer()
                    }
                    TextField("Klasör adı", text: $name)
                }
                Section("Renk") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8)) {
                        ForEach(Folder.palette, id: \.self) { hex in
                            Circle().fill(Color(hex: hex)).frame(width: 30, height: 30)
                                .overlay(Circle().stroke(Color.primary, lineWidth: color == hex ? 3 : 0).padding(-3))
                                .onTapGesture { color = hex; Haptics.tap() }
                                .accessibilityLabel(Text("Renk \(hex)"))
                                .accessibilityAddTraits(color == hex ? .isSelected : [])
                        }
                    }
                }
                Section("Simge") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 14) {
                        ForEach(Folder.symbols, id: \.self) { item in
                            Image(systemName: item)
                                .font(.title3)
                                .frame(width: 40, height: 40)
                                .background(symbol == item ? Color(hex: color).opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                                .onTapGesture { symbol = item; Haptics.tap() }
                        }
                    }
                }
            }
            .navigationTitle(folder == nil ? "Yeni Klasör" : "Klasörü Düzenle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let folder { name = folder.name; color = folder.colorHex; symbol = folder.symbol }
            }
        }
    }

    private func save() {
        if let folder {
            folder.name = name; folder.colorHex = color; folder.symbol = symbol
        } else {
            let new = Folder(name: name, colorHex: color, symbol: symbol)
            new.sortIndex = nextIndex
            context.insert(new)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

/// Bir klasörün klipleri.
struct FolderClipsView: View {
    let folder: Folder
    @AppStorage(SettingsKey.funMode) private var funMode = true

    var body: some View {
        let clips = (folder.clips ?? []).filter { !$0.isTrashed && !$0.isHidden }.sorted { $0.createdAt > $1.createdAt }
        ScrollView {
            if clips.isEmpty {
                EmptyStateView(symbol: folder.symbol, title: "Klasör boş", message: "Klip detayında \"Klasöre taşı\" ile ekleyin.")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 14)], spacing: 16) {
                ForEach(clips) { clip in ClipCard(clip: clip, funMode: funMode) }
            }
            .padding()
        }
        .navigationTitle(folder.name)
    }
}
