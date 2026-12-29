import UIKit
import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import ClipsKit

/// Paylaş eklentisi: Safari, Fotoğraflar ve her uygulamadan metin, URL, resim, GIF, video ve dosya kabul eder.
final class ShareViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        let attachments = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
            .map(ProviderBox.init)
        let pageTitle = (extensionContext?.inputItems as? [NSExtensionItem])?.first?.attributedContentText?.string ?? ""

        let root = ShareView(boxes: attachments, initialNote: pageTitle) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        } onCancel: { [weak self] in
            self?.extensionContext?.cancelRequest(withError: NSError(domain: "Clips", code: 0))
        }
        let host = UIHostingController(rootView: root)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        host.didMove(toParent: self)
    }
}

struct ShareView: View {
    let boxes: [ProviderBox]
    let initialNote: String
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var container = ClipStore.makeContainer()
    @State private var inputs: [ClipInput] = []
    @State private var loading = true
    @State private var title = ""
    @State private var note = ""
    @State private var tags = ""
    @State private var folderID: UUID?
    @State private var folders: [Folder] = []
    @State private var saving = false
    @State private var result: String?
    @State private var detected: [ClipKind] = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if loading {
                        HStack { ProgressView(); Text("İçerik okunuyor…").foregroundStyle(.secondary) }
                    } else if inputs.isEmpty {
                        Label("Desteklenen içerik bulunamadı", systemImage: "exclamationmark.triangle")
                    } else {
                        ForEach(Array(detected.enumerated()), id: \.offset) { _, kind in
                            Label(kind.title, systemImage: kind.symbol)
                        }
                    }
                } header: {
                    Text("Algılanan tür")
                }

                Section("Bilgiler") {
                    TextField("Başlık", text: $title)
                    TextField("Not", text: $note, axis: .vertical).lineLimit(1...4)
                    TextField("Etiketler (virgülle)", text: $tags).textInputAutocapitalization(.never)
                    Picker("Klasör", selection: $folderID) {
                        Text("Klasörsüz").tag(UUID?.none)
                        ForEach(folders) { folder in Label(folder.name, systemImage: folder.symbol).tag(Optional(folder.id)) }
                    }
                }

                if !AppGroup.isAvailable {
                    Section {
                        Label("App Group etkin değil: klip uygulamada görünmeyebilir. README'deki App Group adımını yapın.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.footnote)
                    }
                }

                if let result {
                    Section {
                        Label(result, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.headline)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .navigationTitle("Clips'e Kaydet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç", action: onCancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await save() }
                    } label: {
                        if saving { ProgressView() } else { Text("Kaydet").fontWeight(.bold) }
                    }
                    .disabled(loading || inputs.isEmpty || saving)
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        folders = (try? container.mainContext.fetch(FetchDescriptor<Folder>(sortBy: [SortDescriptor(\.sortIndex)]))) ?? []
        inputs = await ItemLoader.inputs(from: boxes)
        // Web sayfası paylaşımında metin + URL birlikte gelir; URL varsa yinelenen metni at.
        if inputs.contains(where: { if case .url = $0 { return true } else { return false } }) {
            inputs.removeAll { if case .text = $0 { return true } else { return false } }
        }
        detected = inputs.map { input in
            switch input {
            case .text(let text): return ClipClassifier.classify(text: text).kind
            case .url: return .link
            case .file(let url, _): return ClipClassifier.kind(forFileExtension: url.pathExtension)
            case .data(_, let type, _): return ClipClassifier.kind(for: UTType(type) ?? .data)
            }
        }
        if note.isEmpty, inputs.count == 1, case .url = inputs[0] { note = initialNote }
        loading = false
    }

    private func save() async {
        saving = true
        let context = container.mainContext
        let folder = folders.first { $0.id == folderID }
        let options = ClipSaver.Options(
            title: title,
            note: note,
            tags: tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            folder: folder
        )
        let outcome = await ClipSaver(context: context).save(inputs, options: options)
        UINotificationFeedbackGenerator().notificationOccurred(outcome.saved.isEmpty ? .warning : .success)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { result = outcome.summary }
        saving = false
        try? await Task.sleep(for: .seconds(0.9))
        onDone()
    }
}
