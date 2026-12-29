import SwiftUI
import SwiftData
import ClipsKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system.rawValue
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.lavender.rawValue
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.funMode) private var funMode = true
    @AppStorage(SettingsKey.autoClean) private var autoCleanDays = 0
    @State private var currentIcon = AppIconChoice.primary.rawValue
    @State private var cleanedMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Görünüm") {
                    Picker("Tema", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                        ForEach(AppTheme.allCases) { theme in
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(theme.gradient)
                                    .frame(width: 46, height: 46)
                                    .overlay {
                                        if themeRaw == theme.rawValue {
                                            Image(systemName: "checkmark").font(.headline.bold()).foregroundStyle(.white)
                                                .transition(.scale.combined(with: .opacity))
                                        }
                                    }
                                    .scaleEffect(themeRaw == theme.rawValue ? 1.08 : 1)
                                Text(theme.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .onTapGesture {
                                Haptics.tap()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { themeRaw = theme.rawValue }
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(themeRaw == theme.rawValue ? [.isSelected, .isButton] : .isButton)
                        }
                    }
                    .padding(.vertical, 6)

                    Toggle(isOn: $funMode) {
                        Label("Eğlence modu", systemImage: "theatermasks.fill")
                    }
                    Text("Açıkken kartlar türlerine göre gazete kupürü, posta kartı, terminal, film şeridi, plak, fiş ve yapışkan not gibi görünür.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle(isOn: $haptics) { Label("Titreşim (haptik)", systemImage: "iphone.radiowaves.left.and.right") }
                }

                Section("Uygulama simgesi") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(AppIconChoice.allCases) { icon in
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(LinearGradient(colors: icon.preview, startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 60, height: 60)
                                        .overlay(Image(systemName: "paperclip").font(.title.bold()).rotationEffect(.degrees(-35)).foregroundStyle(.white))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(Color.accentColor, lineWidth: currentIcon == icon.rawValue ? 3 : 0).padding(-4))
                                    Text(icon.title).font(.caption2)
                                }
                                .onTapGesture { setIcon(icon) }
                                .accessibilityElement(children: .combine)
                                .accessibilityAddTraits(.isButton)
                            }
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 4)
                    }
                }

                Section {
                    Picker(selection: $autoCleanDays) {
                        Text("Kapalı").tag(0)
                        Text("30 gün").tag(30)
                        Text("60 gün").tag(60)
                        Text("90 gün").tag(90)
                    } label: {
                        Label("Otomatik temizlik", systemImage: "sparkles")
                    }
                    if autoCleanDays > 0 {
                        Button("Şimdi temizle") {
                            let count = ClipStore.autoClean(olderThanDays: autoCleanDays, in: context)
                            cleanedMessage = String(localized: "\(count) klip çöp kutusuna taşındı")
                        }
                    }
                } header: {
                    Text("Temizlik")
                } footer: {
                    Text(cleanedMessage ?? String(localized: "Düzenlenmemiş (başlık, not, etiket, klasör eklenmemiş), sabitlenmemiş ve favori olmayan klipler seçilen süre sonunda çöpe gider. Çöp 30 gün sonra boşalır."))
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Label("Diğer Uygulamalardan Yapıştır: İzin Ver", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Pano izni")
                } footer: {
                    Text("Ayarlar > Clips > Diğer Uygulamalardan Yapıştır > İzin Ver seçilirse widget ve Kontrol Merkezi düğmesi her seferinde \"Yapıştırmaya izin ver\" sormaz.")
                }

                Section("Daha fazla") {
                    NavigationLink { StatsView() } label: { Label("İstatistikler", systemImage: "chart.bar.xaxis") }
                    NavigationLink { SetupGuideView(isOnboarding: false, embedded: true) } label: { Label("Kurulum rehberi", systemImage: "wand.and.stars") }
                    NavigationLink { DiagnosticsView() } label: { Label("Tanılama", systemImage: "stethoscope") }
                }

                Section {
                    Label(AppGroup.isAvailable ? "Paylaşılan alan (App Group) etkin" : "App Group kapalı: widget ve paylaş eklentisi verileri göremez",
                          systemImage: AppGroup.isAvailable ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(AppGroup.isAvailable ? Color.green : Color.orange)
                    #if CLIPS_CLOUDKIT_YES
                    Label("iCloud senkronu açık", systemImage: "icloud.fill")
                    #else
                    Label("iCloud senkronu kapalı (yalnızca bu cihaz)", systemImage: "icloud.slash")
                    #endif
                } header: {
                    Text("Gizlilik")
                } footer: {
                    Text("Clips hiçbir veriyi sunucuya göndermez, takip yapmaz. Bağlantı önizlemesi için yalnızca bağlantının kendi sitesine istek gider.")
                }

                Section {
                    LabeledContent("Sürüm", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                    LabeledContent("Yapı", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")
                }
            }
            .navigationTitle("Ayarlar")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { dismiss() } } }
            .onAppear { currentIcon = UIApplication.shared.alternateIconName ?? AppIconChoice.primary.rawValue }
        }
    }

    private func setIcon(_ icon: AppIconChoice) {
        Haptics.tap()
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                withAnimation(.spring) { currentIcon = icon.rawValue }
            } catch {
                currentIcon = UIApplication.shared.alternateIconName ?? AppIconChoice.primary.rawValue
            }
        }
    }
}
