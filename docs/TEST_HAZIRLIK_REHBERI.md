# OffNav — Saha ve Paylaşım Test Hazırlık Rehberi (`v1.2.0+16`)

Bu rehber, **Faz 1 – Faz 6** kapsamında tamamlanan tüm saha kayıt, checkpoint kurtarma, doğa koruma odaklı %100 uygulama içi paylaşım, garaj uyumu ve grup etkinlik moderasyon özelliklerinin cihaz üzerinde hızlıca doğrulanması için hazırlanmıştır.

---

## 1. Derlenen Paketler ve Altyapı Durumu

- **Sürüm:** `1.2.0+16` (`pubspec.yaml`)
- **Doğrudan Test APK'sı (Hazır & Derlendi):**
  `offnav/build/app/outputs/flutter-apk/app-debug.apk`
- **İmzalı Release APK / Play Console AAB (İstendiğinde Tek Komut):**
  ```powershell
  Set-Location "e:\AI\Cursor\OffNav\offnav"
  flutter build apk --release
  flutter build appbundle --release
  ```
- **Firestore Kuralları & İndeksleri (`offnav-9c214`):**
  `offnav/firestore.rules` ve `offnav/firestore.indexes.json` canlı Firebase ortamına başarıyla deploy edildi (`firebase deploy --only firestore` -> **Deploy complete!**).
- **Statik Analiz & Otomatik Testler:**
  - `flutter analyze` -> **0 hata / 0 uyarı**
  - `flutter test` (`test/field_and_sharing_test.dart` + `test/widget_test.dart`) -> **8/8 test başarılı**

---

## 2. Adım Adım Saha & Fonksiyon Test Listesi

### Test A — Kayıt Güvenliği, Arka Plan GPS & Harita Katmanları (Faz 1 & Faz 2)
1. **Keşfet > Rota oluştur** ekranını açın; sağ üstteki katman ikonundan **Standart / Arazi / Uydu** geçişini kontrol edin.
2. **Kaydı başlat** butonuna basın -> telefon ekranını kilitleyin veya başka bir uygulamaya geçin:
   - Android bildirim çubuğunda *"OffNav Saha Kaydı Sürüyor"* bildiriminin aktif kaldığını doğrulayın.
3. **Duraklat** -> birkaç saniye bekleyip **Devam et** deyin:
   - Önceki GPS izinin silinmediğini ve mola süresinin sayaçtan düşüldüğünü doğrulayın.
4. Alt şeritteki **Hızlı Pin** butonlarıyla (*Çamur*, *Ağaç/Engel*, *Kavşak*, *Kamp/Su*) klavye açmadan anlık işaret bırakın.
5. Sağ üstteki **SOS** butonuna dokunup kurtarma koordinatı kopyalama kartını test edin.
6. **Kaydet** butonuna basın -> İnternet kapalıyken dahi anında takılmadan kaydettiğini, internet açıldığında **Bulutta yayında** rozetine geçtiğini kontrol edin.

### Test B — Checkpoint Budama, Kesinti Kurtarma ve Üstüne Ekleme (Faz 3)
1. Kayıt sırasında **CP Doğrula** çipine basarak doğrulanmış checkpoint mühürleyin; üst bilgi kartından veya **Checkpoint Yönetimi** panelinden **Son CP'yi sil** ile hatalı son bölümü budayın.
2. Kayıt açıkken uygulamayı tamamen kapatın (Force Close) ve yeniden açın:
   - Keşfet üst bandında **"Yarım kalan rota kaydı var — Devam et"** kurtarma kartının çıktığını doğrulayın.
3. **Parkurlarım** sekmesinde kayıtlı bir rotanın menüsünden (**⋮**) **Kayda devam et / ekle** veya **Düzenle / CP buda** seçeneğini açıp mevcut rotanın üstüne ekleme yapın.
4. Bir rotayı haritada takip ederken (**Haritada aç**) **Kokpit (Heading-Up)**, **Ters Yön (Dönüş Modu)** ve **Hız / Rakım / Kalan km HUD** göstergelerini kontrol edin.

### Test C — %100 Uygulama İçi Kontrollü Bölge Dışı Paylaşım (Faz 4)
1. Bir rotayı **Özel (Hassas Nokta)** veya **Sadece Davetli Ekip** görünürlüğüyle kaydedin -> Aynı ildeki başka bir hesabın genel **Keşif Akışı**nda görünmediğini doğrulayın.
2. Rota detayından veya **Parkurlarım > ⋮ > Paylaşım bileti üret (6 hane)** menüsünden **48 Saat · En fazla 5 kişi** seçerek 6 haneli kod üretin.
3. Farklı bir ildeki ikinci hesapla **Keşfet > Sağ Üst Bilet İkonu (Paylaşım Kodu Gir)** alanına kodu girin:
   - İkinci hesabın il değiştirmeden rotayı **Parkurlarım > Benimle Paylaşılanlar (Davetli)** altında açabildiğini ve dışarıya `.gpx` çıkaramadığını doğrulayın.
4. Rota sahibi ekrandan **Kapat (Revoke)** butonuna bastığında ikinci hesabın erişiminin anında kesildiğini doğrulayın.
5. **Etkinlikler** sekmesinde organizatör hesabıyla etkinlik detayından **Bölge Dışı Ekip Davet Kodu** üretip rota bağlayın; farklı ildeki hesapla **Etkinlikler > Davet Kodu** üzerinden katılıp hem etkinliğin hem bağlı rotanın açıldığını doğrulayın.

### Test D — Garaj Kapasite Matrisi <-> Rota Uyumu (Faz 5)
1. **Garaj** sekmesinde aracınızın lastik (`A/T`, `M/T` veya `Asfalt`), `4L` ve `Vinç` bilgilerini kaydedin.
2. **Zor + M/T+ + Vinç Önerilir** etiketli bir rotaya girdiğinizde **Garaj Uygunluk Kartı**nın aracınıza göre yeşil (*Garajına Uygun*) veya eksik donanım maddeleriyle turuncu/kırmızı uyarı ürettiğini doğrulayın.

### Test E — Grup Etkinlik Kayıt Odası & Lider Moderasyonu (Faz 6)
1. **Etkinlikler > Konvoy Odası** ekranından lider olarak yeni oda kurun (6 haneli `joinCode` üretilir).
2. İkinci cihazdan aynı 6 haneli kodla odaya katılın -> Her iki cihazda da Keşfet üst butonunun turuncu **"Etkinlik Kaydını Başlat"** moduna geçtiğini doğrulayın.
3. Kaydı tamamlayıp kaydettiğinizde verinin doğrudan `routes` yerine `eventDrafts` havuzuna gittiğini ve **Profilim > Ödül Merkezi** altında anında **+10 Offroad Kredisi** tanımlandığını doğrulayın.
4. Lider cihazdan **Lider Moderasyon & Rota Birleştirme Ekranı**nı açın:
   - Alt şeritte katılımcı isimlerine dokunarak rotaları parlatın.
   - Birbirine **50 metre** yakın saha işaretlerinin mor **50m Küme** ikonu olarak birleştiğini görün; kümeye dokunup en doğru pini onaylayın (`publicPins`).
   - **Ana Rota Olarak Belirle** butonuyla seçilen rotayı yayınlayın; diğer katılımcının Offroad Kredisinin silinmediğini doğrulayın.
