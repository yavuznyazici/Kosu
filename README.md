# Koşu – Android koşu takip uygulaması

Türkçe arayüzlü, çevrimdışı çalışabilen, kişisel verileri cihazda tutan Flutter uygulaması.

## Özellikler
- 15.12.2026 başlangıç tarihli ilk 90 günlük koş-yürü şablonu; 90. günden sonra da devam eden dinamik plan.
- Başlangıç profili (34 yaş, erkek, 181 cm, 85 kg, 6.000 adım); profil alanları düzenlenebilir.
- Adaptif plan: son antrenmanlar, zorluk, enerji, ağrı, uyku ve yorgunluk yanıtlarına göre ilerleme / aynı seviyede kalma / hafifletme / dinlenme.
- Normal ve alarm modlu interval zamanlayıcısı. Alarm modunda sonraki interval yalnızca büyük OK düğmesiyle başlar.
- Yerel günlük hatırlatma (varsayılan 19:00), takvim, antrenman geçmişi, notlar ve ölçümler.
- 12 istatistik bölümü; mesafe ve kilo yalnızca girilmiş verilerden hesaplanır.
- Günlük hazırlık kontrolü, yüzme erişimi alternatifi, rozetler ve haftalık görevler.
- JSON yedekleme/dışa aktarma ve tüm verileri silme.

## Gereksinimler
- Flutter stable (Dart 3.4+)
- Android Studio / Android SDK
- Android 8.0+ önerilir

## Çalıştırma
```bash
flutter create . --platforms=android --org=com.example --project-name=kosu
flutter pub get
flutter analyze
flutter test
flutter run
```

## APK
```bash
flutter build apk --release
```
APK: `build/app/outputs/flutter-apk/app-release.apk`

## GitHub Actions
`.github/workflows/build-apk.yml`, push veya manuel çalıştırmada analiz, test ve release APK üretir. APK Actions artifact olarak yüklenir.

## Bildirim ve alarm notları
Android 13+ bildirim izni istenir. Android sürümü/üretici, pil optimizasyonu, tam ekran bildirim ve alarm izinleri arka plan davranışını etkileyebilir. Uygulama alarm teslimini her cihazda garanti etmez. Alarm modunda interval değişimi kullanıcı OK onayı olmadan yapılmaz. Uygulama süreç tarafından sonlandırılırsa mevcut oturumun güvenli şekilde kurtarılması cihaz davranışına bağlıdır; gerçek cihaz testi gereklidir.

## Veri ve gizlilik
Profil, ölçüm, antrenman ve değerlendirme verileri `shared_preferences` içinde yerel JSON olarak saklanır. Ağ servisi, reklam veya analitik entegrasyonu yoktur. Hassas verileri dışa aktarılan yedek dosyasını koruyun.

## Önemli sınır
Bu kaynak paketi Flutter SDK bulunmayan geliştirme ortamında oluşturuldu. Burada `flutter analyze`, gerçek cihaz testi veya APK derlemesi çalıştırılamadı. GitHub Actions dosyası bunları Flutter kurulu CI ortamında yapacak şekilde hazırlanmıştır. APK üretilmiş gibi sunulmamaktadır.
