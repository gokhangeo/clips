import SwiftUI
import ClipsKit

/// Kurulum: uygulamayı açmadan kaydetme yollarını adım adım, animasyonlu kartlarla anlatır.
struct SetupGuideView: View {
    var isOnboarding: Bool
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visibleCount = 0

    struct Step: Identifiable {
        let id: Int
        let symbol: String
        let color: Color
        let title: LocalizedStringKey
        let body: LocalizedStringKey
        let path: [LocalizedStringKey]
        var buttonTitle: LocalizedStringKey?
        var url: String?
    }

    private var steps: [Step] {
        [
            Step(id: 0, symbol: "info.circle.fill", color: .gray,
                 title: "Neden kestirme?",
                 body: "iOS güvenlik kuralı gereği hiçbir uygulama panoyu arka planda sessizce okuyamaz. Kestirmeler uygulaması ise panoyu okuyabilir. Bu yüzden \"Panoyu Al\" + \"Clips'e Kaydet\" kestirmesi Clips'i hiç açmadan kaydeder.",
                 path: []),
            Step(id: 1, symbol: "square.stack.3d.up.fill", color: .purple,
                 title: "1. Kestirmeyi oluşturun",
                 body: "Kestirmeler uygulamasında yeni kestirme açın, iki eylem ekleyin ve adını \"Clips'e Kaydet\" yapın.",
                 path: ["Kestirmeler", "+", "Eylem Ekle: Panoyu Al", "Eylem Ekle: Clips'e Kaydet", "Dosyalar: Pano"],
                 buttonTitle: "Kestirmeler'i aç", url: "shortcuts://create-shortcut"),
            Step(id: 2, symbol: "hand.tap.fill", color: .blue,
                 title: "2. Arkaya Dokun'a atayın",
                 body: "iPhone'un arkasına iki ya da üç kez dokununca kestirme çalışsın.",
                 path: ["Ayarlar", "Erişilebilirlik", "Dokunma", "Arkaya Dokun", "İki Kez Dokun", "Clips'e Kaydet"],
                 buttonTitle: "Ayarlar'ı aç", url: UIApplication.openSettingsURLString),
            Step(id: 3, symbol: "button.horizontal.top.press.fill", color: .orange,
                 title: "3. Ya da Eylem Düğmesi'ne",
                 body: "iPhone 15 Pro ve sonrası: yan taraftaki Eylem Düğmesi'ne basılı tutunca kaydetsin.",
                 path: ["Ayarlar", "Eylem Düğmesi", "Kestirme", "Clips'e Kaydet"]),
            Step(id: 4, symbol: "apps.iphone.badge.plus", color: .green,
                 title: "4. Widget ekleyin",
                 body: "Ana ekranda boş bir yere basılı tutun, Düzenle > Widget Ekle > Clips. \"+ Panodan Kaydet\" düğmesi Clips'i bir anlığına açar, panoyu kaydeder ve \"Kaydedildi\" ekranını gösterir. Kilit ekranına ve iOS 18 Kontrol Merkezi'ne de ekleyebilirsiniz.",
                 path: ["Ana ekran", "Düzenle", "Widget Ekle", "Clips"]),
            Step(id: 5, symbol: "doc.on.clipboard.fill", color: .pink,
                 title: "5. Yapıştırma iznini verin",
                 body: "Her seferinde \"Yapıştırmaya izin ver\" sorusu çıkmasın diye izni kalıcı açın.",
                 path: ["Ayarlar", "Clips", "Diğer Uygulamalardan Yapıştır", "İzin Ver"],
                 buttonTitle: "Clips ayarlarını aç", url: UIApplication.openSettingsURLString),
            Step(id: 6, symbol: "square.and.arrow.up.fill", color: .teal,
                 title: "6. Paylaş menüsü",
                 body: "Safari, Fotoğraflar ya da herhangi bir uygulamada Paylaş > Clips'e Kaydet. Başlık, not, klasör ve etiket ekleyip tek dokunuşla kaydedin. Clips listede yoksa paylaş menüsünün sonundaki \"Diğer\"den ekleyin.",
                 path: ["Paylaş", "Clips'e Kaydet"]),
            Step(id: 7, symbol: "mic.fill", color: .indigo,
                 title: "7. Siri ve hızlı eylemler",
                 body: "\"Hey Siri, panoyu Clips'e kaydet\" deyin. Uygulama simgesine uzun basınca Panodan Kaydet, Yeni Not ve Ara hızlı eylemleri çıkar.",
                 path: [])
        ]
    }

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(isOnboarding ? "Başlayalım" : "Bitti") { dismiss() }.fontWeight(.bold)
                        }
                    }
            }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if isOnboarding {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Clips'e hoş geldiniz").font(.largeTitle.bold())
                        Text("Kopyaladığınız her şeyi tek yerde, türüne göre düzenli tutar.").foregroundStyle(.secondary)
                    }
                    .padding(.bottom, 4)
                }
                ForEach(steps) { step in
                    StepCard(step: step) {
                        if let string = step.url, let url = URL(string: string) { openURL(url) }
                    }
                    .opacity(step.id < visibleCount || reduceMotion ? 1 : 0)
                    .offset(y: step.id < visibleCount || reduceMotion ? 0 : 40)
                    .scaleEffect(step.id < visibleCount || reduceMotion ? 1 : 0.94)
                }
            }
            .padding()
        }
        .navigationTitle(isOnboarding ? "" : "Kurulum")
        .task {
            guard !reduceMotion else { return }
            for index in 1...steps.count {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { visibleCount = index }
                try? await Task.sleep(for: .milliseconds(110))
            }
        }
    }
}

private struct StepCard: View {
    let step: SetupGuideView.Step
    let action: () -> Void
    @State private var pulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: step.symbol)
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(step.color.gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .symbolEffect(.pulse, options: .repeating, isActive: pulse && !reduceMotion)
                Text(step.title).font(.headline)
            }
            Text(step.body).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if !step.path.isEmpty {
                FlowLayout(spacing: 4) {
                    ForEach(Array(step.path.enumerated()), id: \.offset) { index, item in
                        HStack(spacing: 4) {
                            if index > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                            Text(item)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(step.color.opacity(0.15), in: Capsule())
                        }
                    }
                }
            }
            if let title = step.buttonTitle {
                Button(action: action) { Text(title).frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .tint(step.color)
            }
        }
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { pulse = true }
        .accessibilityElement(children: .contain)
    }
}
