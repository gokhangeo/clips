import SwiftUI
import SwiftData
import ClipsKit

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.autoClean) private var autoCleanDays = 0
    @AppStorage(SettingsKey.onboarded) private var onboarded = false
    @State private var chipFrames: [ClipCategory: CGRect] = [:]
    @State private var showOnboarding = false

    var body: some View {
        @Bindable var model = model
        ZStack {
            HomeView()
                .onPreferenceChange(ChipFrameKey.self) { frames in
                    Task { @MainActor in chipFrames = frames }
                }

            ConfettiView(token: model.confettiToken)
                .ignoresSafeArea()

            if let flight = model.flight {
                FlyingBadge(flight: flight, target: chipFrames[flight.category], reduceMotion: reduceMotion) {
                    model.landFlight()
                }
                .id(flight.id)
            }

            if let toast = model.toast {
                VStack {
                    Spacer()
                    ToastView(toast: toast)
                        .padding(.bottom, 110)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .animation(.spring(duration: 0.4), value: model.toast)
            }

            if model.isSaving {
                ProgressView()
                    .controlSize(.large)
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
        }
        .animation(.spring(duration: 0.45), value: model.toast)
        .fullScreenCover(item: $model.savedScreen) { screen in
            SavedScreenView(screen: screen)
        }
        .sheet(isPresented: $showOnboarding) {
            SetupGuideView(isOnboarding: true)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { becameActive() }
        }
        .onChange(of: model.pendingAction) { _, action in
            if action != nil, scenePhase == .active { model.processPending(context: context) }
        }
        .task {
            // Soğuk açılışta scenePhase değişmeden .active başlayabilir; bekleyen işleri burada da işle.
            if scenePhase == .active { becameActive() }
            if !onboarded {
                onboarded = true
                showOnboarding = true
            }
        }
    }

    private func becameActive() {
        model.processPending(context: context)
        model.enrichPending(context: context)
        if autoCleanDays > 0 {
            ClipStore.autoClean(olderThanDays: autoCleanDays, in: context)
        }
    }
}

/// Çiplerin ekran konumları (uçuş animasyonunun hedefi).
struct ChipFrameKey: PreferenceKey {
    static let defaultValue: [ClipCategory: CGRect] = [:]
    static func reduce(value: inout [ClipCategory: CGRect], nextValue: () -> [ClipCategory: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

/// Yeni klip simgesinin ekranın ortasından ilgili kategori çipine uçması.
struct FlyingBadge: View {
    let flight: AppModel.Flight
    let target: CGRect?
    let reduceMotion: Bool
    let onLand: () -> Void
    @State private var progress: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let global = proxy.frame(in: .global)
            let start = CGPoint(x: global.width / 2, y: global.height * 0.42)
            let end: CGPoint = {
                guard let target else { return CGPoint(x: global.width / 2, y: 120) }
                return CGPoint(x: target.midX - global.minX, y: target.midY - global.minY)
            }()
            // Yay biçimli yol: ortada yukarı kavis.
            let control = CGPoint(x: (start.x + end.x) / 2 + 60, y: min(start.y, end.y) - 120)
            let t = progress
            let x = (1 - t) * (1 - t) * start.x + 2 * (1 - t) * t * control.x + t * t * end.x
            let y = (1 - t) * (1 - t) * start.y + 2 * (1 - t) * t * control.y + t * t * end.y
            Image(systemName: flight.kind.symbol)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(Circle().fill(.tint))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                .scaleEffect(1.2 - 0.75 * t)
                .opacity(t > 0.96 ? 0 : 1)
                .position(x: x, y: y)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            if reduceMotion {
                onLand()
                return
            }
            withAnimation(.easeInOut(duration: 0.75)) { progress = 1 }
            try? await Task.sleep(for: .seconds(0.78))
            onLand()
        }
    }
}

/// Widget / Kontrol Merkezi'nden gelinip kaydedildikten sonra kalınan "Kaydedildi" ekranı.
struct SavedScreenView: View {
    let screen: AppModel.SavedScreen
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.theme) private var themeRaw = AppTheme.lavender.rawValue
    @State private var appeared = false

    var body: some View {
        let theme = AppTheme(rawValue: themeRaw) ?? .lavender
        ZStack {
            theme.gradient.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                ZStack {
                    Circle().fill(.white.opacity(0.18)).frame(width: 170, height: 170)
                        .scaleEffect(appeared ? 1 : 0.4)
                    Image(systemName: screen.symbol)
                        .font(.system(size: 64, weight: .bold))
                        .foregroundStyle(.white)
                        .symbolEffect(.bounce, value: appeared)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.white, .green)
                        .offset(x: 58, y: 58)
                        .scaleEffect(appeared ? 1 : 0)
                }
                Text(screen.message)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Text("Uygulamadan çıkmak için ekranın altından yukarı kaydırın.")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("Kliplerimi Göster")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.white, in: Capsule())
                        .foregroundStyle(theme.accent)
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? .default : .spring(response: 0.5, dampingFraction: 0.55)) { appeared = true }
        }
    }
}
