# Saha İyileştirmeleri, Checkpoint ve Kontrollü Paylaşım Yol Haritası

> **Durum:** Tüm fazlar (Faz 1 – Faz 6) tamamlandı ve doğrulandı.
> **Temel İlkeler:** KISS (Keep It Simple), Çevrimdışı Öncelikli (Offline-First), Doğa Koruma Odaklı Kontrollü Paylaşım (Leave No Trace).

---

## Faz 1 — Kayıt Güvenliği, Temel Paylaşım Onarımı ve Harita Katmanları (Acil Çekirdek)

1. **Çoklu Kayıt Sorununun Çözümü (`RouteCreateScreen`):**
   - `_isSaving` kilidi ve görsel yükleniyor durumu.
   - Tekil `draftId` ile yerel-öncelikli (`CourseLocalStore`) anında kayıt; Firestore senkronunun ekranı bloklamadan arka plana alınması.
   - Kayıt açıkken yanlışlıkla geri çıkışa karşı `PopScope` onayı.
2. **Mevcut Bulut Paylaşım Kırılmalarının Onarımı:**
   - `UserCourseRepository.addDownload`: Sadece `courses` değil, `routes` koleksiyonundan da tam paket (`routePois`, `description`, `recordingDurationSeconds`) indirilmesi.
   - `RouteRepository.upsertUserRouteFromBundle` ve `RouteDoc`: `recordingDurationSeconds` alanının korunması; güncellemede `createdAt` ezilmemesi.
   - `firestore.rules`: Rota sahibinin (`ownerUid == request.auth.uid`) kendi rotasını il bilgisinden bağımsız her zaman okuyabilmesi.
   - `watchCityRoutes`: Profil il değişimine reaktif abonelik (`asyncExpand`) ve hata görünürlüğü (`snap.hasError`).
   - Uygulama açılışında / bağlantı geldiğinde bekleyen yerel rotaların otomatik bulut senkronu ve yerel kartlarda **Bulut Senkron Rozeti**.
3. **Harita Görünüm Katmanı (Hızlı Saha Kazanımı):**
   - `RouteCreateScreen`, `CourseRouteMapScreen` ve `LiveMapScreen` ekranlarında tek dokunuşla **Standart / Arazi (Terrain) / Uydu (Hybrid)** geçiş butonu.

---

## Faz 2 — Arka Plan Kayıt Dayanıklılığı ve Kabin Ergonomisi

1. **Kesintisiz Kayıt (`Foreground Service` + `Wakelock`):**
   - Android `FOREGROUND_SERVICE_LOCATION` + bildirimli ön plan konum servisi (ekran kapandığında, kilitlendiğinde veya telefon görüşmesinde GPS akışının kesilmemesi).
   - Kayıt ve rota takip ekranlarında ekranı açık tutma (`Wakelock`).
2. **Gerçek Duraklat / Devam Et (`Pause / Resume`):**
   - Durdurup devam ettirildiğinde mevcut `_trackPoints` izinin silinmemesi.
   - Mola sürelerinin toplam sürüş süresinden düşülmesi ve canlı saniye sayacı (`Timer`).
3. **Hızlı Saha İşaretleme & Takip HUD:**
   - Kayıt sırasında klavye açmadan tek dokunuşla GPS konumuna **Hızlı Pin** (*Çamur*, *Ağaç/Engel*, *Tehlike*, *Kavşak*, *Kamp/Su*).
   - Takip ekranında **Yön Yukarı (Heading-Up)** kamera kilidi, **Hız + Rakım + Kalan Mesafe** HUD ve **Rotayı Ters Yönde Takip Et (Dönüş Modu)**.
   - Tek dokunuşla **Kurtarma / Acil Durum Konumu Kopyala & SMS/WhatsApp Paylaş** kartı.

---

## Faz 3 — Checkpoint Mimarisi, Geri Sarma ve Mevcut Rotaya Ekleme

1. **İki Katmanlı Checkpoint Modeli (`CourseBundle` + Geriye Dönük Uyumluluk):**
   - Ham GPS izi (`accuracy <= 25m` filtreli) + üst katmanda `RouteCheckpoint` dizisi (`pointIndex`, `lat`, `lng`, `timestamp`, `isVerified`).
   - Her ~250–300 metrede bir ve duraklatmalarda otomatik checkpoint üretimi + anlık disk taslağı (`active_recording_draft.json`).
   - Uygulama kapanması / şarj bitmesi sonrası açılışta **"Yarım Kalan Kayda Son Checkpoint'ten Devam Et"** kurtarma akışı.
2. **Kayıt Esnasında Geri Sarma & Doğrulanmış Konumdan Devam:**
   - Seçilen hatalı son checkpoint'leri tek hamlede budama (çıkmaz patika / GPS sapması temizliği).
   - Aracın bulunduğu güncel konumu **Doğrulanmış Son Checkpoint** olarak mühürleyip kaydı sürdürme (arada mesafe varsa vadi üstünden düz çizgi çekmemek için segment ayırma / birleştirme kontrolü).
3. **Kayıtlı Rotayı Düzenleme ve Üstüne Ekleme (`Extend / Resume Route`):**
   - Eski rotalarda `encodedPolyline` üzerinden sanal checkpoint üretimi ile tam geriye dönük uyum.
   - Haritalı **Checkpoint Budama** ekranı ve **"Bu Rotanın Üzerine Kayda Devam Et"** (*Üzerine Güncelle* veya *Farklı Kaydet*).

---

## Faz 4 — Doğa Koruma Odaklı %100 Uygulama İçi Kontrollü Bölge Dışı Paylaşım

1. **Dışarı Dosya Çıkarmama Prensibi (Sıfır Harici GPX Export):**
   - Rotalar `.gpx` / `.kml` vb. ham dosya olarak uygulama dışına **çıkarılmaz**. Tüm paylaşım OffNav ekosisteminin içinde başlar ve biter.
   - Böylece hassas doğa/kamp noktalarının kontrolsüz platformlara sızması teknik olarak engellenir, erişim süresi dolduğunda veya rota sahibi paylaşımı kapattığında veri gerçekten korunur ve saha işaretleri (`routePois`) / güncellemeler canlı kalır.
2. **Rota Görünürlük Seviyeleri (`visibility`) ve İl Değişimi Koruması:**
   - `private` (Yalnızca Ben / Hassas Doğa & Kamp Noktası — genel Keşif'e düşmez).
   - `city` (Aynı İldeki Üyeler — mevcut yerel Keşif vitrini; tüm illeri tarama suistimaline karşı profil il değişimine makul süre sınırı).
   - `shared_pass` / `group_only` (Genel vitrine kapalı; yalnızca davet bileti veya kapalı grup üyelerine açık).
3. **Bölge Dışı Ekipler İçin "Kontrollü Paylaşım Bileti" (`RouteSharePass` — QR & 6 Haneli Kod):**
   - Farklı illerden buluşan ekipler veya şehirlerarası arkadaşlar için bürokrasisiz uygulama içi erişim: Rota sahibi **Süreli (ör. 48 saat etkinlik boyu) / Kişi Limitli / Süresiz** bir 6 haneli kod veya QR üretir.
   - Kodu giren / QR okutan misafir kullanıcıda (`routes/{id}/sharedWith/{uid}`) rota tüm POI ve notlarıyla uygulama içindeki **"Benimle Paylaşılanlar"** sekmesinde açılır.
   - Rota sahibi dilediği an erişimi tek tuşla geri çekebilir (`revoke`); **Yeniden Paylaşım Kilidi (`allowReshare: false`)** ile misafirin rotayı başkasına aktarması engellenir.
   - **Etkinlik Misafir Geçişi:** Farklı ilden davetle gelen katılımcılar etkinlik davet koduyla katıldığında, profil illerini değiştirmeden o etkinliği ve bağlı parkuru uygulama içinde görebilir.

---

## Faz 5 — Garaj Kapasite Matrisi <-> Rota Uyumu

- Rota kaydederken kullanılan garaj aracını ve zemin/zorluk seviyesini etiketleme.
- Keşif ve paylaşılan rota detayında kullanıcının kendi garajındaki araca göre otomatik **Donanım Uygunluk Bildirimi** (lastik tipi, vinç, low-range uyumu).

---

## Faz 6 — Grup Etkinlik Kayıt ve Lider Moderasyon Sistemi (`event_future_plan`)

- Detayları `docs/event_future_plan.md` içinde tanımlanan `eventRooms`, `eventDrafts`, Offroad Kredisi, 50m Pin Kümeleme ve Lider Ana Rota Birleştirme modülü. (Faz 4'teki `visibility` ve `groupId` altyapısı bu faza doğrudan zemin hazırlar.)
