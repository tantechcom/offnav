# Event Future Plan — Grup Etkinlik Kayıt ve Lider Onay (Moderasyon) Sistemi

> **Durum:** Tamamlandı (`Faz 6` kapsamında uygulandı ve `flutter analyze` ile doğrulandı)
> **Prensip:** KISS (Keep It Simple) — mevcut bireysel rota kayıt ve `routes` akışını bozmadan paralel katman olarak kurgulanacak.

---

## 1) Veritabanı Mimarisi (Firestore Koleksiyonları)

- **Mevcut bireysel akış korunur:** Bireysel GPS kayıtları mevcut `CourseBundle` -> `routes` (ana harita rotaları) hattından çalışmaya devam eder.
- **`eventRooms` (Etkinlik Odası & Lobi):**
  - `roomId`, `joinCode` (6 haneli benzersiz kod), `leaderUid`, `cityId`
  - `state`: `open` | `recording` | `awaiting_merge` | `closed`
  - Katılımcı listesi (`members/{uid}` veya `participantUids[]`)
- **`eventDrafts` (Etkinlik Taslakları):**
  - Grup kaydı yapan üyeler internete bağlandığında veriler doğrudan `routes` koleksiyonuna **çıkmaz**, `eventDrafts` havuzuna senkronize edilir.
  - Alanlar: `eventId`, `roomId`, `participantUid`, `participantName`, `leaderUid`, `encodedPolyline`, `routePois`, `recordingDurationSeconds`, `status` (`pending_moderation` | `merged_primary` | `discarded`), `createdAt`, `syncedAt`.
  - **Sosyal & Topluluk Tohum Alanları (zorunlu varsayılanlar):**
    - `visibility`: `"public"` (ileride `"group_only"` desteği için altyapı)
    - `groupId`: `""` (şimdilik boş string)
- **`routes` (Ana Harita Yayını):**
  - Lider "Ana Rota Olarak Belirle" dediğinde yalnızca seçilen taslak `routes` koleksiyonuna `visibility: "public"` ve `groupId: ""` tohum alanlarıyla aktarılır; diğer taslak rotalar silinir / arşivlenir.
- **`publicPins` (Onaylanan Grup Pinleri):**
  - Liderin küme incelemesinden onayladığı saha işaretleri `publicPins` koleksiyonuna (`lat`, `lng`, `category`, `title`, `note`, `ownerUid`, `eventId`, `visibility: "public"`, `groupId: ""`) yazılır.

---

## 2) Etkinlik Oluşturma, Lobi ve Bağlama Duyarlı Kayıt (UI/UX)

1. İnternet çeken noktada lider "Etkinlik Odası" kurar (`leaderUid`); sistem 6 haneli `joinCode` üretir.
2. Katılımcılar 6 haneli kodla odaya dahil olur; cihazda aktif oturum (`ActiveEventSession`) tutulur.
3. Aktif bir etkinlik oturumu varken ana ekrandaki klasik **"Rota oluştur / Kaydı başlat"** aksiyonu bağlama duyarlı olarak renk ve etiket değiştirip **"Etkinlik Kaydını Başlat"** olur.
4. Üretilen tüm GPS izi ve saha işaretleri (POI/Pin) yerel pakette `eventId` etiketiyle saklanır.

---

## 3) Çevrimdışı -> Çevrimiçi Senkronizasyon ve Offroad Kredisi Kuralı

- Arazi dönüşü internet bağlantısı sağlandığında `eventId` etiketli yerel paketler otomatik olarak `eventDrafts` koleksiyonuna gönderilir.
- **Kredi İş Kuralı:** "Offroad Kredisi" (`users/{uid}.offroadCredits`), liderin onayına bağlı **değildir**. Kullanıcının verisi `eventDrafts` havuzuna başarıyla senkronize olduğu anda (idempotent kontrol ile tek seferlik) anında tanımlanır. Lider birleştirme sırasında başka bir kullanıcının rotasını/pinini seçip diğerlerini silse bile katılımcının kredisi geri alınmaz.

---

## 4) Lider Moderasyon Ekranı (Harita Üzerinde Seçim & Kümeleme)

- **Rota Seçimi (Ortalama Almadan Tekil Seçim):**
  - Katılımcıların çizdiği rotalar matematiksel olarak birleştirilmez.
  - Harita üzerinde farklı soluk renklerle üst üste çizilir; alt şeritte katılımcı isimleri listelenir.
  - Lider bir isme dokunduğunda o kişinin rotası parlar/kalınlaşır; **"Ana Rota Olarak Belirle"** onayıyla yalnızca o rota `routes` koleksiyonuna (`visibility: "public"`, `groupId: ""` ile) taşınır ve diğer taslak rotalar temizlenir.
- **Pin Çakışması (50 m Spatial Clustering):**
  - Aynı etkinliğe ait birbirine **50 metre** çapında yakın saha işaretleri haritada tek bir **"İncelenecek Küme" (Cluster)** ikonu olarak gösterilir.
  - Lider kümeye dokunduğunda o noktadaki tüm katılımcı pinlerini (başlık, kategori, detaylı açıklama) karşılaştırmalı görür; en doğru olanı seçip onaylar. Onaylanan pin `publicPins` koleksiyonuna geçer, kümedeki diğer taslak pinler silinir.

---

## 5) Uygulama Faz Sırası (Başlangıç Onayı Verildiğinde)

1. Şema, `users` kredi alanı ve Firestore güvenlik kuralları (`firestore.rules` + indeksler)
2. `ActiveEventSession` state yönetimi (`ChangeNotifier`) + `EventRoomRepository` + Lobi UI (6 haneli kod)
3. Bağlama duyarlı kayıt butonu + yerel pakette `eventId` etiketleme
4. `EventDraftRepository` + çevrimdışı senkron kuyruğu + idempotent Offroad Kredisi servisi
5. `LeaderMergeMapScreen`: çoklu polyline önizleme ve ana rota yayını
6. 50m mekansal pin kümeleme (`ClusterReviewSheet`) ve `publicPins` onayı
