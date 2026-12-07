# YZM379 — Vaka #27: Üniversite ÖBS — Ders Seçim Haftası Kayıt Yükü Krizi

**Öğrenci:** Sudenur Yazıcı (`#27`) · **Dil:** Ruby 3.4 (Standart Kütüphane)

---

## Vaka: Üniversite Öğrenci Bilgi Sistemi (ÖBS) — Ders Seçim Haftası Kayıt Yükü Krizi

* **Kim acı çekiyor?** Öğrenciler (zaman aşımı ve ders seçememe) ve Sistem/DevOps ekibi (veritabanı kilitlenmesi ve 503 çökmesi)
* **↑ İyileşen:** Herkesin aynı anda erişimi — İlk denemede başarılı erişim oranı (`%`) ve ortalama yanıt süresi (`ms`)
* **↓ Bozulan:** Sistem kararlılığı — Hata / 503 zaman aşımı oranı (`%`) ve veritabanı kilit çakışması (`adet`)
* **TRIZ Çözümü:** **#1 Bölümleme (Zamanda Ayırma — 4 sınıf/öncelik zaman dilimi)** + **#10 Ön Eylem (pencere öncesi önkoşul/kredi doğrulaması)** + **Koşulda Ayırma (Jev + "Hiçbiri")**
  * *Gerekçe:* Tüm öğrencilerin (`400–1200` eşzamanlı talep) aynı saniyede tek veritabanı kilidine saldırması yerine zaman penceresini 4 dilime bölerek tepe eşzamanlılığı 4× düşürmek, önkoşul/kredi hatalarını pencere açılmadan filtrelemek ve belirsiz/sınır talepleri `Jev` karar noktasıyla kuyruğa veya danışmana ayırmak.
* **Jev karar noktası:** *"Ders seçim haftası yüksek yük ve kontenjan baskısı altında bu öğrenci talebi nasıl yönlendirilmeli?"* → **`[Kayıt, Bekleme Listesi, Danışmana Yönlendir, Hiçbiri]`** (`data/secenekler.yml`)

### Öncesi / Sonrası Ölçüm Tablosu (5 Koşu — `ruby yenilik.rb --olcum`)

| Ölçüm (5 Koşu Ort., `400..1200` talep) | Önce (TRIZ Yok) | Sonra (TRIZ #1 + #10 + Jev) | Değişim |
| :--- | :---: | :---: | :---: |
| **↑ Başarılı Erişim Oranı (%)** | %46.5 | **%99.6** | **+53.1 puan** |
| **↓ Hata / 503 Oranı (%)** | %53.5 | **%0.4** | **-53.1 puan** |
| **↓ Ortalama Yanıt Süresi (ms)** | 300.6 ms | **14.9 ms** | **20.2× daha hızlı** |
| **↓ DB Kilit Çakışması (adet)** | 356 adet | **14 adet** | **-%96.1 azalma** |
| **⚡ Jev Karar Süresi (ms)** | — | **0.01 ms** *(yerel)* | Canlı Jev API: ~100–250 ms |

<details>
<summary>5 Koşunun Tam Dökümü (400, 600, 800, 1000, 1200 Talep)</summary>

| Koşu | Talep | ↑ Başarılı Erişim | ↓ Hata / 503 (%) | ↓ Yanıt (ms) | ↓ Kilit Çak. | Jev (ms) |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | 400 | %70.0 → %100.0 | %30.0 → %0.0 | 94.3 → 13.0 ms | 50 → 0 | 0.01 ms |
| 2 | 600 | %48.8 → %100.0 | %51.2 → %0.0 | 225.0 → 13.5 ms | 233 → 0 | 0.01 ms |
| 3 | 800 | %40.4 → %100.0 | %59.6 → %0.0 | 306.3 → 14.0 ms | 366 → 0 | 0.01 ms |
| 4 | 1000 | %37.6 → %100.0 | %62.4 → %0.0 | 391.8 → 14.5 ms | 500 → 0 | 0.01 ms |
| 5 | 1200 | %35.8 → %98.0 | %64.2 → %2.0 | 485.4 → 19.7 ms | 633 → 71 | 0.01 ms |
| **ORT.** | **800** | **%46.5 → %99.6** | **%53.5 → %0.4** | **300.6 → 14.9 ms** | **356 → 14** | **0.01 ms** |

</details>

### Çalıştırma Komutları

```bash
# İnteraktif CLI (Simülasyon + Paralel Thread Oyunlaştırma + Vaka Kartı):
ruby yenilik.rb

# Doğrudan 5 koşuluk Önce/Sonra ölçüm tablosu:
ruby yenilik.rb --olcum

# Canlı TypeSafe Jev / Gemini Decision API ile çalıştırma (anahtar ENV'den okunur):
JEV_API_KEY="your-key" ruby yenilik.rb --canli

# Ağsız Minitest birim testleri (SahteModel + StringIO):
ruby -Ilib -Itest test/test_all.rb
```

### Yapamadıklarım
1. **Gerçek Üniversite ÖBS Veritabanı Yerine Simülasyon:** Gerçek bir üniversite ÖBS üretim veritabanına erişimimiz olmadığı için eşzamanlı kilit çakışmaları ve 503 zaman aşımı yükü Ruby içinde deterministik bir kayıt yükü simülatörüyle modellendi.
2. **Canlı `JEV_API_KEY` Kota / Ücret Erişimi:** Kodda `Net::HTTP` + `JSON` ile gerçek TypeSafe Jev (`/v1/systemone`) ve Gemini Decision API (`GEMINI_API_KEY`) istemcisi, `retry` ve `case/in` ayrıştırıcısı tamamen yazıldı ve sahte HTTP yanıtlarıyla test edildi; ancak yerel ortamda ücretli `JEV_API_KEY` tanımlı olmadığı için yukarıdaki 5 koşuluk ölçüm tablosunda deterministik yerel karar yedeği çalıştırıldı.
3. **Windows `CLAUDE.md` Dosya Sistemi Sembolik Bağı:** Windows ortamında yönetici/Geliştirici Modu yetkisi olmadan NTFS `mklink` sembolik bağı oluşturulamadığı için `CLAUDE.md`, `AGENTS.md`'ye yönlendiren referans dosyası olarak tutulmaktadır.

---

## Uygulanan Ruby Cookbook Tarifleri & Mimari

* **Veri ve Şema (`data/secenekler.yml`, `data/talepler.yml`, `lib/modeller.rb`):** `YAML.safe_load_file(..., symbolize_names: true)` ile yüklenir; `Data.define` ile değişmez `Secenek`, `Talep`, `KosuOlcumu` nesnelerine dönüştürülür. TRIZ matrisinde dizi anahtar `[iyilesen, bozulan]` ve boş hücrede çökmemek için `fetch { @varsayilan_cozumler }` kullanılır.
* **Karar Motoru (`lib/jev_istemcisi.rb`):** `case/in` pattern matching ile yanıt doğrulanır ve `"Hiçbiri"` (`hicbiri`) yüksek veya birinci geldiğinde program cevap uydurmaz. Süre ölçümü `Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)` (`yield` bloğu) ile yapılır; ağ hatalarında 3 deneme `retry` ve `.cause` korunur.
* **Oyunlaştırma (`lib/oyun_turu.rb`):** Kullanıcı talebi değerlendirirken model `Thread.new` içinde arka planda paralel koşar. `loop` + `Integer(satir.strip, 10, exception: false)` ile girdi alınır, `sort_by` + `with_index(1)`, `case/when` + `Range`, `sum`, `tally`, `minmax_by` ve `format` + `<<~` ile karne ve rozet üretilir.
* **Testler (`test/`):** `SahteModel` (ördek tipleme) ve `StringIO` ile ağa çıkmadan 16 test (`60` assertion) yeşil geçer.

---

## Dizin Yapısı

```text
.
├── .gitignore
├── .ruby-version              # 3.4
├── AGENTS.md                  # YZM379 Ruby Cookbook Ratchet kuralları
├── CLAUDE.md                  # AGENTS.md bağlantısı
├── README.md                  # Vaka kartı, 5 koşu ölçüm tablosu, komutlar, Yapamadıklarım
├── yenilik.rb                 # CLI giriş noktası
├── data/
│   ├── secenekler.yml         # Vaka #27 metadata, Jev seçenekleri (+ Hiçbiri), TRIZ matrisi
│   └── talepler.yml           # Örnek öğrenci ders seçim talepleri
├── lib/
│   ├── modeller.rb            # Data.define değer nesneleri ve VeriDeposu
│   ├── jev_istemcisi.rb       # Net::HTTP + JSON Jev/Gemini API istemcisi, retry, case/in, olc
│   ├── kayit_simulatoru.rb    # Önce / Sonra 5 koşuluk kayıt yükü simülasyonu ve rapor
│   └── oyun_turu.rb           # Paralel Thread oyunlaştırma, ceza, karne ve rozet
└── test/
    ├── test_all.rb
    ├── test_helper.rb         # SahteModel ve StringIO yardımcıları
    ├── test_veri_yukleme.rb
    ├── test_jev_ayristirma.rb
    ├── test_kayit_simulatoru.rb
    └── test_oyun_turu.rb
```

---

## Ek Kaynakça
1. K. Rea, *"TRIZ and Software — 40 Principle Analogies"*, The TRIZ Journal, 2001 ([Bölüm 1](https://metodolog.ru/triz-journal/archives/2001/09/e/index.htm) · [Bölüm 2](https://metodolog.ru/triz-journal/archives/2001/11/e/index.htm)).
2. D. Mann, *"TRIZ For Software?"*, 2004 ([PDF](https://www.metodolog.ru/triz-journal/archives/2004/10/04.pdf)).
3. S. Ranjan, *"We put TypeSafe AI's Jev to work on three fraud problems"*, Sardine Engineering Blog ([Kaynak](https://www.sardine.ai/blog/typesafe-ai-jev-fraud-detection)).
