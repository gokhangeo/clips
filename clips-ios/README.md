# Clips (iPhone)

Kopyaladığınız her şeyi (metin, not, kod, telefon, e-posta, adres, bağlantı, resim, GIF, video, PDF/dosya) türünü
kendisi tanıyarak tek yerde toplayan, animasyonlu bir iPhone uygulaması. Swift 6, SwiftUI, SwiftData, iOS 17+
(Kontrol Merkezi düğmesi iOS 18+). Hiçbir veri sunucuya gitmez, takip yoktur.

- Kaynak: bu klasör (`gokhangeo/rea` deposu, `clips-ios/`)
- Kurulum sayfası (imzalı IPA): https://gokhangeo.github.io/imzali/ → **Clips** → Safari'de **Yükle**
- Sürümler: `clips-ios-v1.N` etiketli GitHub Release'leri

## İçindekiler
1. [Klasör ağacı](#klasör-ağacı)
2. [Neyi nerede değiştireceğim? (Config.xcconfig)](#neyi-nerede-değiştireceğim)
3. [Apple Developer portalı: App ID, App Group, yetkiler](#apple-developer-portalı)
4. [Derleme yolları](#derleme-yolları)
5. [GitHub secret'ları ve Mac'siz sertifika hazırlama](#github-secretları)
6. [İlk derleme](#ilk-derleme)
7. [IPA'yı iPhone'a yükleme](#ipayı-iphonea-yükleme)
8. [Kestirme, Arkaya Dokun, Eylem Düğmesi, widget](#kestirme-arkaya-dokun-eylem-düğmesi-widget)
9. [Uygulama ikonu](#uygulama-ikonu)
10. [Sık karşılaşılan derleme hataları](#sık-karşılaşılan-derleme-hataları)
11. [Mimari notlar](#mimari-notlar)

## Klasör ağacı

```
clips-ios/
├── Config.xcconfig              ← TEK AYAR DOSYASI (Team ID, Bundle ID ön eki, App Group, CloudKit bayrağı)
├── project.yml                  ← XcodeGen proje tanımı (.xcodeproj depoya girmez)
├── ExportOptions-AdHoc.plist    ← kendi cihazınıza yükleme
├── ExportOptions-AppStore.plist ← TestFlight / App Store
├── Gemfile, fastlane/           ← ASC API anahtarıyla TestFlight'a yükleme
├── imza/yetki-hazirla.py        ← Codemagic imzasında yetkileri profile göre daraltır
├── araclar/
│   ├── ikon.svg                 ← ikon tasarımı (vektör)
│   ├── ikon-uret.py             ← 4 ikonun PNG'sini üretir (Pillow)
│   └── ceviriler.py             ← Localizable.xcstrings (TR kaynak + EN) üretir
├── ClipsKit/                    ← ortak framework (uygulama + widget + paylaş eklentisi)
│   ├── Model/  Clip.swift, Folder.swift, ClipKind.swift (tür, bağlantı alt türü, kategori)
│   ├── Services/
│   │   ├── AppGroup.swift          ← App Group kapsayıcısı, ortak işaretler
│   │   ├── ClipStore.swift         ← SwiftData kapsayıcısı, "zaten kayıtlı", otomatik temizlik
│   │   ├── ClipClassifier.swift    ← içerik türü tanıma (NSDataDetector, kod sezgisi, URL alt türü, UTType)
│   │   ├── ClipSaver.swift         ← girdileri sınıflandırıp kaydeder (tek ortak yol)
│   │   ├── ItemLoader.swift        ← NSItemProvider → girdi (pano, paylaş, sürükle-bırak)
│   │   ├── LinkMetadataFetcher.swift ← LinkPresentation: başlık, açıklama, küçük resim, favicon
│   │   └── MediaProcessor.swift    ← EXIF, video küçük resmi + süre, PDF sayfa sayısı + önizleme
│   ├── Intents/ (uygulama + widget hedeflerine derlenir)
│   │   ├── SaveToClipsIntent.swift       ← "Clips'e Kaydet" (uygulamayı AÇMADAN)
│   │   └── SaveFromPasteboardIntent.swift← "Panodan Kaydet" (widget/Kontrol Merkezi/Siri)
│   └── Localizable.xcstrings
├── Clips/                       ← ana uygulama
│   ├── App/ ClipsApp, AppDelegate (hızlı eylemler), AppModel, AppShortcuts (Siri), Settings (tema, ikon, haptik)
│   ├── Views/ Home, ClipDetail, Composer, Folders, Logbook (arşiv/çöp), Calendar, Settings, Stats, SetupGuide, Root
│   ├── Components/ ClipCard (nesne kartları), MediaViews (GIF, konfeti, boş durum, akış yerleşimi)
│   └── Resources/ Assets.xcassets (4 ikon), Localizable.xcstrings, PrivacyInfo.xcprivacy
├── ClipsWidgets/                ← ana ekran (küçük/orta), kilit ekranı, iOS 18 Kontrol Merkezi
└── ClipsShare/                  ← Paylaş eklentisi
```
Ayrıca depo kökünde: `.github/workflows/clips-ios.yml` (GitHub Actions) ve `codemagic/clips.sh` + `codemagic.yaml > clips-ios` (Codemagic).

## Neyi nerede değiştireceğim?

Yalnızca **`Config.xcconfig`** dosyasının ilk iki satırı:

```
CLIPS_TEAM_ID = RDYFR8KV2N          ← developer.apple.com > Account > Membership > Team ID
CLIPS_BUNDLE_PREFIX = com.gokhan    ← com.KULLANICIADI
```
Bunlardan türetilenler:

| Ne | Değer |
|---|---|
| Uygulama | `com.gokhan.clips` |
| Widget | `com.gokhan.clips.widgets` |
| Paylaş eklentisi | `com.gokhan.clips.share` |
| App Group | `group.com.gokhan.clips` |
| iCloud (isteğe bağlı) | `iCloud.com.gokhan.clips` |

Ön eki değiştirirseniz `ExportOptions-*.plist` içindeki bundle ID'leri de değiştirin (GitHub iş akışı bunları zaten
otomatik yazıyor). CloudKit senkronu için `CLIPS_CLOUDKIT = YES` yapın ve App ID'lerde iCloud/CloudKit'i açın; varsayılan
**kapalı**.

## Apple Developer portalı

Ücretli hesapla https://developer.apple.com/account > **Certificates, IDs & Profiles**:

1. **App Group** (TEK ELLE ADIM, API bunu yapamıyor): Identifiers > sağ üstte filtre **App Groups** > **+** >
   Description `Clips`, Identifier `group.com.gokhan.clips` > Continue > Register.
2. **App ID'ler** (Codemagic bunları kendisi açar; GitHub yolunda elle): Identifiers > **+** > App IDs > App >
   - `com.gokhan.clips` (Clips), `com.gokhan.clips.widgets` (Clips Widgets), `com.gokhan.clips.share` (Clips Share)
   - Her birinde Capabilities > **App Groups** işaretli.
3. **App Group'u App ID'lere atama**: Her App ID'yi açın > App Groups satırında **Configure** (Edit) >
   `group.com.gokhan.clips` seçin > Continue > Save. (Mevcut profiller geçersiz olur; yeniden üretilir.)
4. **Cihaz** (ad-hoc için): Devices > **+** > iPhone'un UDID'si. UDID'yi Finder/iTunes, ya da
   https://udid.tech gibi bir profil sayfasıyla öğrenebilirsiniz.
5. İsteğe bağlı **iCloud**: App ID'lerde iCloud > CloudKit > `iCloud.com.gokhan.clips` kapsayıcısı.

App Group yapılmazsa uygulama yine çalışır (veri uygulamanın kendi alanında durur); ama widget ve paylaş eklentisi
ortak veriyi göremez. Ayarlar ekranının "Gizlilik" bölümü App Group'un etkin olup olmadığını gösterir.

## Derleme yolları

| Yol | Ne zaman | Çıktı |
|---|---|---|
| **Codemagic** (`codemagic.yaml > clips-ios`) | `main`'de `clips-ios/` değişince otomatik | Ad Hoc imzalı IPA → gokhangeo.github.io/imzali + `clips-ios-v1.N` |
| **GitHub Actions** (`.github/workflows/clips-ios.yml`) | Elle (Run workflow) ya da `clips-ios-v*` etiketi | IPA artifact; etikette Release'e de eklenir |

Codemagic yolunda yeni secret gerekmez: depodaki mevcut dağıtım sertifikası ve App Store Connect API anahtarı
kullanılır, üç Ad Hoc profil her derlemede API ile üretilir (kayıtlı tüm iPhone'lar). GitHub macOS dakikaları
1 Aralık 2026'ya kadar bittiği için GitHub iş akışı şimdilik otomatik tetiklenmez.

## GitHub secret'ları

Depo > Settings > Secrets and variables > Actions > **New repository secret**.

### A) Elle imza (sertifika + profiller)

| Secret | İçerik |
|---|---|
| `BUILD_CERTIFICATE_BASE64` | Apple Distribution sertifikası `.p12`, base64 |
| `P12_PASSWORD` | `.p12` parolası |
| `KEYCHAIN_PASSWORD` | Rastgele herhangi bir parola (geçici anahtar zinciri için) |
| `PROFILE_APP_BASE64` | `com.gokhan.clips` profili (.mobileprovision), base64 |
| `PROFILE_WIDGET_BASE64` | `com.gokhan.clips.widgets` profili, base64 |
| `PROFILE_SHARE_BASE64` | `com.gokhan.clips.share` profili, base64 |
| `TEAM_ID` | 10 karakterlik Team ID |

Profillerin üçünde de App Group yetkisi açık olmalı (yukarıdaki 3. adım profillerden ÖNCE yapılmalı).
Ad-hoc için profil türü **Ad Hoc**, TestFlight için **App Store Connect**.

### B) App Store Connect API anahtarı (otomatik imza + TestFlight)

| Secret | İçerik |
|---|---|
| `ASC_KEY_ID` | App Store Connect > Users and Access > Integrations > App Store Connect API > anahtarın Key ID'si |
| `ASC_ISSUER_ID` | Aynı sayfadaki Issuer ID |
| `ASC_KEY_P8_BASE64` | İndirilen `AuthKey_XXXX.p8` dosyası, base64 (yalnızca bir kez indirilebilir) |
| `TEAM_ID` | Team ID |

Anahtar rolü **App Manager** (ya da Admin) olmalı. `asc-testflight` için App Store Connect'te bir kez
**My Apps > + > New App** ile `com.gokhan.clips` uygulama kaydını açın.

### Mac olmadan sertifika hazırlama (Windows / Linux, OpenSSL)

Windows'ta OpenSSL Git for Windows ile gelir ("Git Bash" açın). Komutlar Linux'ta aynıdır.

```bash
# 1) Özel anahtar + CSR (sertifika imzalama isteği)
openssl genrsa -out clips_dist.key 2048
openssl req -new -key clips_dist.key -out clips_dist.csr \
  -subj "/emailAddress=EPOSTA@ornek.com/CN=Gokhan Elgul/C=TR"

# 2) developer.apple.com > Certificates > + > "Apple Distribution" > clips_dist.csr yükle > distribution.cer indir

# 3) .cer (DER) -> PEM -> .p12
openssl x509 -inform DER -in distribution.cer -out distribution.pem
openssl pkcs12 -export -legacy -inkey clips_dist.key -in distribution.pem \
  -name "Apple Distribution" -out clips_dist.p12 -passout pass:P12_PAROLASI
#   (OpenSSL 1.1 kullanıyorsanız -legacy bayrağını silin. macOS anahtar zinciri yeni şifrelemeyi
#    okuyamadığı için OpenSSL 3'te -legacy gereklidir.)

# 4) base64 (tek satır) — çıktıyı secret değeri olarak yapıştırın
base64 -w0 clips_dist.p12 > p12.txt            # Linux / Git Bash
base64 -w0 Clips_AdHoc.mobileprovision > app.txt
```
PowerShell'de base64: `[Convert]::ToBase64String([IO.File]::ReadAllBytes("clips_dist.p12")) | Set-Content p12.txt`

**Profiller:** developer.apple.com > Profiles > **+** > Ad Hoc (ya da App Store Connect) > App ID seç > sertifika >
cihazlar > ad ver (`Clips AdHoc`, `Clips Widgets AdHoc`, `Clips Share AdHoc`) > indir. Üç profili ayrı ayrı base64'e
alıp `PROFILE_*_BASE64` secret'larına koyun. `clips_dist.key` ve `.p12` dosyalarını güvenli saklayın, depoya koymayın.

## İlk derleme

1. Portalda App Group adımını yapın (yukarıda 1-3).
2. **Codemagic:** bu klasör `main`'e girince derleme kendiliğinden başlar. Başlamazsa codemagic.io > rea >
   **Start new build** > iş akışı **Clips iOS**, dal `main`.
3. **GitHub Actions:** Actions > **Clips iOS** > Run workflow > yöntem seçin:
   `secret-adhoc`, `secret-appstore`, `asc-adhoc`, `asc-testflight`. Etiketle: `git tag clips-ios-v1.0 && git push --tags`.
4. Derleme hatası olursa Codemagic otomatik olarak GitHub'da "Clips iOS derleme hatası" kaydı açar; GitHub
   Actions'ta `Clips-derleme-log` artifact'ı oluşur. Günlüğü yapıştırmanız yeterli.

## IPA'yı iPhone'a yükleme

- **Ad Hoc (önerilen, hızlı):** iPhone'da Safari ile https://gokhangeo.github.io/imzali/ > Clips > **Yükle**.
  iPhone'un UDID'si Apple Developer'da kayıtlı olmalı (yeni cihaz eklenince bir sonraki derleme onu da kapsar).
  İlk açılışta Ayarlar > Gizlilik ve Güvenlik > **Geliştirici Modu** açık olmalı (iOS 16+ ad-hoc için istenebilir).
- **TestFlight:** `asc-testflight` ile yükleyin, App Store Connect > TestFlight > kendinizi iç testçi ekleyin,
  iPhone'da TestFlight uygulamasından kurun.
- **Windows'tan kablo ile:** imzalı IPA'yı Sideloadly/iloader ile de yükleyebilirsiniz.

## Kestirme, Arkaya Dokun, Eylem Düğmesi, widget

Uygulamadaki **Menü > Kurulum** ekranı bunları animasyonlu kartlarla anlatır. Kısaca:

1. **Kestirme:** Kestirmeler > **+** > Eylem Ekle: **Panoyu Al** > Eylem Ekle: **Clips'e Kaydet**
   (Dosyalar: *Pano*) > adı "Clips'e Kaydet". Panoyu Kestirmeler okuduğu için Clips açılmaz, "Resim kaydedildi"
   gibi kısa bir kart görünür.
2. **Arkaya Dokun:** Ayarlar > Erişilebilirlik > Dokunma > Arkaya Dokun > İki Kez Dokun > Clips'e Kaydet.
3. **Eylem Düğmesi** (15 Pro+): Ayarlar > Eylem Düğmesi > Kestirme > Clips'e Kaydet.
4. **Widget:** Ana ekran > düzenle > Widget Ekle > Clips (küçük/orta). "+ Panodan Kaydet" Clips'i bir anlığına
   açar, panoyu kaydeder ve "Kaydedildi" ekranında kalır (widget süreçleri panoyu okuyamaz; iOS uygulamanın
   kendini kapatmasına izin vermez). Kilit ekranı widget'ı ve iOS 18 Kontrol Merkezi düğmesi de aynı mantıkla çalışır.
5. **Yapıştırma izni:** Ayarlar > Clips > Diğer Uygulamalardan Yapıştır > **İzin Ver** (her seferinde sormasın).
6. **Siri:** "Panoyu Clips'e kaydet". Uygulama simgesine uzun basınca: Panodan Kaydet, Yeni Not, Ara.
7. **Paylaş:** her uygulamada Paylaş > Clips'e Kaydet (başlık, not, klasör, etiket).

## Uygulama ikonu

Tasarım `araclar/ikon.svg`: mor-mavi geçişli kare arka plan üzerinde beyaz, -24° eğik ataç. iOS köşeleri kendisi
yuvarlatır; bu yüzden PNG tam kare ve saydamlıksızdır. PNG'leri yeniden üretmek için:

```bash
pip install pillow
python araclar/ikon-uret.py     # AppIcon + AppIcon-Gece + AppIcon-Gunes + AppIcon-Nane (1024x1024)
```
Alternatif olarak SVG'yi Inkscape/Figma ile 1024×1024 PNG dışa aktarıp `Clips/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png`
yerine koyabilirsiniz. Alternatif ikonlar Ayarlar > Uygulama simgesi'nden seçilir.

## Sık karşılaşılan derleme hataları

| Hata | Çözüm |
|---|---|
| `Provisioning profile ... doesn't include the com.apple.security.application-groups entitlement` | App Group'u App ID'ye atayın (Portal 3. adım), profili yeniden üretin. Codemagic'te bir sonraki derleme yeni profili kendisi alır. |
| Codemagic günlüğünde `UYARI: profilde group.com.gokhan.clips yok` | Aynı sebep; uygulama App Group'suz imzalandı. Portal 1-3. adımlar. |
| `No profiles for 'com.gokhan.clips' were found` | GitHub A yolunda `PROFILE_*_BASE64` eksik/yanlış ya da profil başka App ID'ye ait. |
| `errSecInternalComponent` / `MAC verification failed` | `.p12` parolası yanlış ya da OpenSSL 3'te `-legacy` olmadan üretildi. |
| `xcodegen: command not found` | `brew install xcodegen` adımı başarısız; yeniden çalıştırın. |
| `ControlWidget is only available in iOS 18.0` | Xcode 16+ gerekli (iOS 18 SDK). İş akışı en yeni kararlı Xcode'u seçer; Codemagic'te Xcode 26. |
| Swift 6 eşzamanlılık hataları (`Sending ... risks causing data races`, `main actor-isolated`) | Günlüğü yapıştırın; ilgili tür `@MainActor`/`nonisolated` olarak düzeltilir. |
| `Unable to install "Clips"` (ad-hoc) | iPhone UDID'si portalda kayıtlı değil ya da derleme cihaz eklenmeden önce yapıldı; yeniden derleyin. |
| `Missing Info.plist value for NSExtension` | `xcodegen generate` çalışmadan derlendi; Info.plist'ler project.yml'den üretilir. |

## Mimari notlar

- **Uygulamayı açmadan kaydetme:** `SaveToClipsIntent` (`openAppWhenRun = false`) içeriği Kestirmeler'den parametre
  olarak alır. iOS panoyu arka planda okumayı yasakladığı için başka yolu yoktur; Clips bu kuralı aşmaya çalışmaz.
- **Widget / Kontrol Merkezi:** `SaveFromPasteboardIntent` (`openAppWhenRun = true`) App Group'a "bekleyen kayıt"
  işareti yazar; uygulama ön plana gelince panoyu okur, konfeti + haptik oynatır, "Kaydedildi" ekranında kalır.
- **Pano izni:** Uygulama içinde SwiftUI `PasteButton` kullanılır; bu düğme "Yapıştırmaya izin ver" uyarısı göstermez.
- **Veri:** SwiftData veritabanı ve medya dosyaları `App Group/Library/Application Support/Clips/` içinde.
- **Gizlilik:** Hiçbir sunucu yok. Bağlantı önizlemesi için LinkPresentation ve sayfanın açıklama etiketi yalnızca
  bağlantının kendi sitesinden okunur. `PrivacyInfo.xcprivacy`: UserDefaults (CA92.1, 1C8F.1) ve dosya zaman damgası
  (C617.1, 3B52.1).
- **Arama kısayolları:** `type:link`, `tür:kod`, `tag:iş`, `etiket:iş`, `folder:ev`, `is:fav`, `is:pin`.
- **Hareketi Azalt:** açıkken uçma, buruşma, kademeli belirme ve konfeti kapanır; yerine yumuşak geçiş kullanılır.
