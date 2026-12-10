# 🎬 Hayatımın Fragmanı

> Kişisel hayatını sinemaya dönüştür.

Kullanıcı fotoğraflarını, videolarını ve birkaç kısa cevabını yükler. Uygulama bunları
**müzikli, altyazılı, sinematik** bir film fragmanına dönüştürür:

- *"2026: Her şey değişmeye başladı."*
- *"Bir şehir, iki insan ve unutulmayacak bir yıl."*
- *"Bu yıl kendimle ilgili öğrendiğim en önemli şey…"*

Uygulama fotoğrafları yalnızca sıraya dizmez, kullanıcının hikâyesini anlatır:
**yılın başı → dönüm noktası → en mutlu an → final**.

---

## Çalıştırma

Proje bir **Swift Playgrounds uygulama paketi** (`Fragman.swiftpm`). İki şekilde açılabilir:

| Cihaz | Nasıl |
|---|---|
| **Mac** | Xcode 15+ ile `Fragman.swiftpm` klasörünü açın → iPhone'unuzu veya simülatörü seçin → ▶︎ Run |
| **iPad** | `Fragman.swiftpm` klasörünü iPad'e aktarın (iCloud Drive / AirDrop) → **Swift Playgrounds** ile açın → ▶︎ |

Gereksinim: iOS 17+. Mac'te gerçek iPhone'a yüklemek için Xcode'da *Signing & Capabilities* bölümünden
Apple ID ekibinizi seçin.

> Not: Bu kod Linux üzerinde yazıldı ve henüz Xcode'da derlenmedi. İlk açılışta küçük
> derleme hataları çıkarsa düzeltmesi kolaydır.

---

## Akış

1. **Anılarını seç** — Fotoğraflar uygulamasından 40'a kadar fotoğraf/video (izin istemeyen `PhotosPicker`).
2. **Hikâyeni anlat** — Film adı, yıl, şehir, kahramanlar ve 4 kısa soru. Fragman metni canlı önizlenir.
3. **Kurguyu düzenle** — Kareler çekim tarihine göre 4 perdeye otomatik dağıtılır; sürükle-bırak ile sırala, perdeler arasında taşı.
4. **Tarzını seç** — Şablon (Nostalji, Romantik, Epik, Kara Film), format (9:16 / 16:9), çözünürlük, müzik.
5. **Oluştur** — Fragman cihazda, internetsiz üretilir; oynat, paylaş, Fotoğraflar'a kaydet.

## Mimari

```
Fragman.swiftpm/
├── App/FragmanApp.swift          Uygulama girişi, tema
├── Models/Models.swift           Proje, medya, perde, şablon, format modelleri
├── Story/ScriptWriter.swift      Cevaplar + medya → çekim listesi (senaryo)
├── Render/
│   ├── TrailerRenderer.swift     Kare kare video (Core Image + AVAssetWriter), Ken Burns,
│   │                             renk düzenleme, film greni, sinema bantları, ses birleştirme
│   ├── TextOverlay.swift         Başlık kartları, altyazı, filigran
│   └── ScoreSynth.swift          Kurguyla senkron, telifsiz sinematik müzik (akor pedi,
│                                 "BRAAAM" vuruşları, gerilim yükselişi, kalp atışı davulu)
├── Services/
│   ├── ProjectStore.swift        Projeleri cihazda saklama
│   ├── MediaImporter.swift       Fotoğraf/video içe aktarma, EXIF tarihi, küçük resim
│   └── StoreManager.swift        StoreKit 2: Premium + fragman başına ödeme
└── Views/                        SwiftUI ekranları
```

### Fragman yapısı (ScriptWriter)

| # | Bölüm | İçerik |
|---|---|---|
| 1 | Açılış | Siyah → *"{yıl} / Her şey değişmeye başladı."* + vuruş → yılın başı kareleri (altyazı: 1. cevap) |
| 2 | Dönüm noktası | *"{ŞEHİR} / Bir şehir."* → kareler → *"İki insan."* → kareler → *"Ve unutulmayacak bir yıl."* + vuruş |
| 3 | En mutlu an | Daha hızlı kurgu (altyazı: 3. cevap) |
| 4 | Ders | *"Bu yıl kendimle ilgili öğrendiğim en önemli şey…"* → *"“{cevap}”"* + vuruş |
| 5 | Final | Çok hızlı kurgu (0.7 sn) + yükselen gerilim |
| 6 | Başlık | **FİLMİN ADI** + vuruş → *"YAKINDA / Sadece senin hayatında."* |

## Gelir modeli

| Ürün | Tür | Ne verir |
|---|---|---|
| Ücretsiz | — | Nostalji + Romantik şablon, 720p, küçük filigran |
| `com.fragman.trailer.hd` | Tüketilebilir | Tek fragman: filigransız, 1080p, tüm şablonlar |
| `com.fragman.premium` | Kalıcı | Tüm şablonlar, 1080p/4K, filigransız, sınırsız |

Ürünleri App Store Connect'te bu kimliklerle oluşturun. Geliştirme sırasında Paywall ekranındaki
**"Geliştirici: Premium'u aç"** anahtarı (yalnızca DEBUG) ile premium özellikleri deneyebilirsiniz.

## Yol haritası

- [ ] **Yapay zekâ ile senaryo**: Cevapları bir LLM'e (ör. Claude API, bir sunucu üzerinden) göndererek kişiye özel başlık cümleleri yazdırmak
- [ ] **Yüz/sahne analizi** (Vision): en iyi kareleri ve en mutlu anları otomatik seçmek
- [ ] Videoların kendi sesinden kısa diyalog parçaları kullanmak
- [ ] Özel etkinlik paketleri: düğün, mezuniyet, doğum günü, yıl sonu şablonları
- [ ] Instagram Reels / TikTok'a doğrudan paylaşım
- [ ] Abonelik (aylık premium şablon paketleri)
- [ ] Gerçek uygulama ikonu ve App Store ekran görüntüleri
