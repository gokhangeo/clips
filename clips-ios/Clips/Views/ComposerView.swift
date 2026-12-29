import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import ClipsKit

/// "+" düğmesi: yeni not yaz, panodan yapıştır, fotoğraf/video ya da dosya seç.
struct ComposerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var model
    @Query(sort: \Folder.sortIndex) private var folders: [Folder]
    @State private var text = ""
    @State private var title = ""
    @State private var tags = ""
    @State private var folder: Folder?
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showImporter = false
    @FocusState private var focused: Bool

    private var detected: ClipClassifier.TextResult { ClipClassifier.classify(text: text) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PasteButton(supportedContentTypes: HomeView.pasteTypes) { providers in
                            let boxes = providers.map(ProviderBox.init)
                            Task { @MainActor in
                                AppModel.shared.savePasted(boxes)
                                AppModel.shared.showComposer = false
                            }
                        }
                        .labelStyle(.titleAndIcon)
                        .buttonBorderShape(.capsule)
                        Spacer()
                        PhotosPicker(selection: $photoItems, maxSelectionCount: 10, matching: .any(of: [.images, .videos])) {
                            Image(systemName: "photo.on.rectangle.angled").font(.title3)
                        }
                        .accessibilityLabel(Text("Fotoğraf veya video seç"))
                        Button { showImporter = true } label: { Image(systemName: "doc.badge.plus").font(.title3) }
                            .accessibilityLabel(Text("Dosya seç"))
                    }
                } footer: {
                    Text("Yapıştır düğmesi \"Yapıştırmaya izin ver\" uyarısı göstermez.")
                }

                Section {
                    TextField("Başlık (isteğe bağlı)", text: $title)
                    TextEditor(text: $text)
                        .frame(minHeight: 180)
                        .focused($focused)
                        .overlay(alignment: .topLeading) {
                            if text.isEmpty {
                                Text("Not, bağlantı ya da kod yazın…").foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 4)
                                    .allowsHitTesting(false)
                            }
                        }
                } header: {
                    Text("Yeni not")
                } footer: {
                    if !text.isEmpty {
                        Label {
                            Text("Algılanan tür: \(detected.kind == .link ? detected.linkKind.title : detected.kind.title)")
                        } icon: {
                            Image(systemName: detected.kind.symbol)
                        }
                        .contentTransition(.opacity)
                        .animation(.easeInOut, value: detected)
                    }
                }

                Section("Düzen") {
                    Picker("Klasör", selection: $folder) {
                        Text("Klasörsüz").tag(Folder?.none)
                        ForEach(folders) { folder in Label(folder.name, systemImage: folder.symbol).tag(Optional(folder)) }
                    }
                    TextField("Etiketler (virgülle)", text: $tags)
                        .textInputAutocapitalization(.never)
                }
            }
            .navigationTitle("Yeni Klip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") { saveText() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .fontWeight(.bold)
                }
            }
            .onAppear { focused = true }
            .onChange(of: photoItems) { _, items in
                guard !items.isEmpty else { return }
                Task { await savePhotos(items) }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result else { return }
                let inputs = urls.map { ClipInput.file($0, suggestedName: $0.lastPathComponent) }
                Task {
                    await model.save(inputs: inputs, context: context, options: options)
                    dismiss()
                }
            }
        }
    }

    private var options: ClipSaver.Options {
        ClipSaver.Options(
            title: title,
            tags: tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            folder: folder
        )
    }

    private func saveText() {
        let inputs = [ClipInput.text(text)]
        Task {
            await model.save(inputs: inputs, context: context, options: options)
            dismiss()
        }
    }

    private func savePhotos(_ items: [PhotosPickerItem]) async {
        var inputs: [ClipInput] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let type = item.supportedContentTypes.first ?? .image
            inputs.append(.data(data, type: type.identifier, suggestedName: ""))
        }
        photoItems = []
        await model.save(inputs: inputs, context: context, options: options)
        dismiss()
    }
}
