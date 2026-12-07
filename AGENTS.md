# AGENTS.md - YZM379 Vaka #27 (Ders Seçim Haftası) Kuralları & Harness

## Proje Özeti
- **Vaka #27 (Sudenur Yazıcı):** Ders seçim haftası kayıt yükü krizi.
- **↑ İyileşen:** Herkesin aynı anda erişimi — ilk denemede başarılı erişim oranı (`%`) ve yanıt süresi (`ms`).
- **↓ Bozulan:** Sistem kararlılığı — hata / 503 oranı (`%`) ve veritabanı kilit çakışması (`adet`).
- **TRIZ Çözümü:** `#1 Bölümleme` (zamanda ayırma: 4 zaman dilimi) + `#10 Ön Eylem` (pencere öncesi doğrulama/hazırlık) + koşulda ayırma (`Jev` karar noktası + `"Hiçbiri"`).

## Ruby Kuralları (YZM379 Cookbook)
1. **Ruby Sürümü:** Ruby 3.4 (`.ruby-version`). Yalnızca standart kütüphane (`net/http`, `uri`, `json`, `yaml`, `minitest`).
2. **Kullanıcı Girdisi:** `Integer(satir.strip, 10, exception: false)` kullan; sessiz `0` döndüren `to_i` YASAK.
3. **Enumerable Deyimleri:** İlk eşleşme için `detect` (`select.first` değil); seç + dönüştür için `filter_map`.
4. **Sıralama:** `sort_by` / `max_by` / `minmax_by`; bloklu `sort` yalnızca çok anahtarlı özel durumlarda.
5. **Değer Nesneleri:** `Data.define` kullan; `OpenStruct` YASAK.
6. **YAML Yükleme:** `YAML.safe_load_file(..., symbolize_names: true)` kullan; `YAML.load` YASAK. Seçenekler ve talepler `data/` altında tutulur.
7. **Süre Ölçümü:** `Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)` (`yield` ile); `Time.now` farkı YASAK.
8. **Gizli Anahtar Hijyeni:** `ENV.fetch` ile oku; `ENV[...]` ile sessiz nil YASAK. Anahtar asla koda veya git geçmişine girmez.
9. **Hata Yönetimi:** İstisna akış kontrolü için kullanılmaz; ağ hatasında `retry` + kök nedeni (`.cause`) koruyan anlamlı `raise`.
10. **Yasaklar:** Monkey patching ve `method_missing` KESİNLİKLE YASAK.
11. **Olasılıklar:** `rand` veya sabit sayı uydurmak yasak; karar modelinden (`JevIstemcisi#sec`) gelen dağılım `case/in` pattern matching ile ayrıştırılır ve `"Hiçbiri"` durumunda cevap uydurulmaz.
12. **Testler:** Ağa çıkan her sınıf bağımlılığı `initialize`'da parametre alır (`http:` / `model:`). Minitest'te ördek tiplemeli `SahteModel` ve `StringIO` ile ağsız test edilir.

## Komutlar
- İnteraktif CLI:
  ```bash
  ruby yenilik.rb
  ```
- Tek Komut 5 Koşuluk Ölçüm Raporu:
  ```bash
  ruby yenilik.rb --olcum
  ```
- Zorunlu Canlı API Modu:
  ```bash
  JEV_API_KEY="..." ruby yenilik.rb --canli
  ```
- Minitest Birim Testleri (Ağsız):
  ```bash
  ruby -Ilib -Itest test/test_all.rb
  ```
