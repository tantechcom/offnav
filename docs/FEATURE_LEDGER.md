# OffNav Feature Ledger

Bu dosya proje seyir defteridir. Yeni ozellik eklemeden once okunur, degisiklikten sonra guncellenir.

## 1) Aktif Ozellikler (Kaynak Gercek)

### Uyelik ve Kota
- Planlar: `amateur`, `usta`, `professional` (`lib/models/membership_plan.dart`)
- Garaj kota: plan bazli
- Indirilen parkur kota: plan bazli
- Parkurlarim kota: plan bazli

### Garaj (arac kaydi)
- Firestore `users/{uid}/vehicles` (`Vehicle`, `VehicleRepository`, `garage_screen`, `vehicle_form_screen`, `vehicle_detail_screen`)
- **ATV / UTV:** lastik tipi yalnız Kar / Çamur / Yazlık (`atv_snow`, `atv_mud`, `atv_summer`); ön ve arka ayrı ölçü `tireSizeFront`, `tireSizeRear`, yazım `21x10-12` (rakam + `x` + `-`); `tireSize` bu türlerde boş tutulur. Eski kayıtta yalnız `tireSize` doluysa düzenlemede öne taşınır.
- **Diğer araç türleri:** tek `lastik ölçüsü` (otomobil formatı `265/65/R17`), chip seti A/T · M/T · …

### Etkinlikler
- Alt menü sekme: Garaj / Keşfet / Etkinlikler (`main_shell.dart`)
- `publicEvents` listesi, detay, katılım (`events_hub_screen.dart`, `event_detail_screen.dart`)
- Görünürlük: kullanıcı `users/{uid}.cityId` ile etkinlik `cityId` eşleşmesi; liste sorgusu `watchUpcomingForCity` + bileşik indeks (`cityId`, `status`, `startAt`)
- Buluşma: `meetLat` / `meetLng` (haritadan seçim, parkur girişi değil); kart ve detayda `EventMapPreview`
- Yer tarifi metni (`locationName`), imkân bayrakları: `amenitiesShopping`, `amenitiesFuel`
- Katılım: `attendees` alt koleksiyonu; listede `displayName` + `joinedAt`; detayda katılımcı listesi
- Oluşturma: Profesyonel plan + profil `cityId` zorunlu (`event_create_screen.dart`, `MeetPointPickScreen`)
- İptal: `status: cancelled` (`cancelEvent`); silme ayrı (`deleteEvent`)
- Kayıt / profil: zorunlu il seçimi (`register_screen.dart`, `profile_edit_screen.dart`, `turkey_provinces.dart`)
- `EventsRepository`, `PublicEvent`, `EventAttendee`; Firestore kuralları `firestore.rules` (şehir eşleşmesi, organizatör alanları)

### Harita / Parkur
- Kesfet sekmesi, Parkurlarim, Indirilenler (`lib/screens/map/map_hub_screen.dart`)
- **Keşif Akışı:** Altta **demo** kartlar (`honaz-camur`, `kazdaglari-sirt`); üstte **Kaydettiğin rotalar** = `user_route_*` yerel JSON, **aynı** `_ExploreCourseCard` + `CourseExploreDetailScreen` (`isUserRecordedRoute`: İndir yok, **Haritada aç**; mesafe `course_route_metrics`)
- **Parkurlarım:** Firestore `users/{uid}/myCourses`; GPS ile kayıt sonrası `UserCourseRepository.addRecordedRouteToMyCourses` ile senkron (kota: `maxSavedMyCourses`; **amatör 5** kişisel kayıt; indirileni taşıma kapalı olsa da kendi rotası eklenebilir); kompakt kart + önce rota bilgi ekranı
- Katalogdan indirme (`lib/screens/map/map_catalog_sheet.dart`)
- Rota detay / rota harita acilisi
- **Rota şema önizleme:** `RoutePolylinePreview` (`lib/widgets/route_polyline_preview.dart`) — encoded polyline → `CustomPainter`; keşif kartı, detay kahramanı, tam ekran önizleme sheet; tema `AppColors` (primary çizgi, chipIdle/card yüzey, grid); polyline yoksa nötr placeholder
- Rota olustur: GPS izi (baslat/durdur), uzun bas / GPS ile yol isareti (POI), tekil taslak ID + `_isSaving` kilidi + çevrimdışı öncelikli anında kayıt + `PopScope` geri çıkış koruması; yerel `CourseBundle` (`syncedToCloud` rozeti dahil) + `routePois` + kayıt süresi saniye (`recordingDurationSeconds` → `routes` bulut senkronu dahil); haritalarda Standart/Arazi/Uydu katman seçici (`MapTypeSelectorButton`) (`route_create_screen.dart`, `route_poi.dart`, `encoded_polyline.dart`, `course_local_store.dart`, `course_route_metrics.dart`, `map_type_selector_button.dart`)

### Reklam ve Odul Sistemi
- Interstitial: oturumda 1 kez (`lib/services/ads_service.dart`)
- Rewarded: reklam izleme +5 puan (Amator akisi)
- 100 puan harcama: 24 saat +1 ekstra indirme hakki
- Profilde "Odul Merkezi" aksiyonlari (`lib/screens/profile_edit_screen.dart`)

### Firebase / Android
- Firestore `users/{uid}` profil kaydi
- Firestore `publicEvents` + `attendees` (kurallar `firestore.rules`; deploy: `firebase deploy --only firestore:rules`)
- Android reklam kimligi izni: `AD_ID`
- AdMob app id manifest metadata: `${ADMOB_APP_ID}`
- Release signing: `android/key.properties` + keystore

## 2) Kritik Alanlar (Yanlislikla Kaldirilmamalidir)

- `google_mobile_ads` bagimliligi (`pubspec.yaml`)
- `AdsService` initialize cagrisi (`lib/main.dart`)
- `AD_ID` izni ve `com.google.android.gms.ads.APPLICATION_ID` metadata (`AndroidManifest.xml`)
- Odule bagli profil alanlari:
  - `rewardPoints`
  - `rewardBonusUntil`
  - `rewardBonusConsumed`
- Indirme kotasi hesaplamasinda bonus dikkate alinmasi (`effectiveMaxDownloadedCourses`)
- Etkinlikler: `canCreatePublicEvents`, `EventsRepository`, `firestore.rules` icindeki `publicEvents` / `attendees`
- Kullanici rotasi: `CourseBundle.routePois` + yerel JSON (`course_bundle.dart`)
- Cursor: `.cursor/rules/feature-impact-guard.mdc` (bu ledger ile birlikte okunur)

## 3) Etki / Cakisma Kontrol Matrisi

Yeni degisiklik yaparken asagidaki satirlari tek tek kontrol et:

- UYELIK veya KOTA degisti mi?
  - Etkilenenler: `membership_plan`, `map_catalog_sheet`, `user_course_repository`, hata mesajlari
- PROFIL MODELi degisti mi?
  - Etkilenenler: `user_profile`, `user_repository`, Firestore alan uyumu
- REKLAM akisi degisti mi?
  - Etkilenenler: `pubspec`, `AdsService`, `main.dart`, `AndroidManifest`, Play Console beyani
- INDIRME akisi degisti mi?
  - Etkilenenler: bonus tuketimi, kota kontrolu, catalog UI durumlari
- RELEASE ayarlari degisti mi?
  - Etkilenenler: keystore yolu, `key.properties`, imza parmak izi
- ETKINLIK veya `publicEvents` kurallari degisti mi?
  - Etkilenenler: `firestore.rules`, `events_repository.dart`, Firebase Console indeksleri, deploy

## 4) Her Ozellik Eklemede Zorunlu Checklist

Is akisi: Her yeni islemde once `.cursor/rules/feature-impact-guard.mdc` ve bu dosyanin bolum 1-3'u okunur; matris (bolum 3) satir satir gozden gecirilir. Sadece istenen ozellik icin kod yazilir; calisan kararli akislara dokunulmaz.

- [ ] Degisiklik hangi mevcut ozellikleri etkiliyor yazildi
- [ ] Yukaridaki kritik alanlardan biri etkileniyorsa not dusuldu
- [ ] `flutter analyze` temiz
- [ ] Gerekliyse `flutter build appbundle --release` alindi
- [ ] Play beyan etkisi (Advertising ID vb.) kontrol edildi
- [ ] Bu dosyada "Degisiklik Kaydi" satiri eklendi

## 5) Degisiklik Kaydi

Format:
- `YYYY-MM-DD | Kisa baslik | Etkilenen dosyalar | Risk | Durum`

Kayitlar:
- 2026-12-01 | Test Hazırlığı & Sürüm `1.2.0+16`: `firestore.rules` ve `firestore.indexes.json` canlı `offnav-9c214` projesine deploy edildi; Faz 1–6 birim test paketi (`test/field_and_sharing_test.dart`) eklendi (`8/8 passed`); Android/Kotlin tam derleme doğrulaması (`app-debug.apk`) ve `docs/TEST_HAZIRLIK_REHBERI.md` hazırlandı | `pubspec.yaml`, `test/field_and_sharing_test.dart`, `docs/TEST_HAZIRLIK_REHBERI.md`, `firestore.rules`, `firestore.indexes.json` | Dusuk | Tamamlandi
- 2026-12-01 | Faz 6 (`event_future_plan`) — Grup Etkinlik Kayıt Odası, Offroad Kredisi ve Lider Moderasyon Sistemi: Bireysel rota akışına dokunmadan `eventRooms` 6 haneli konvoy lobisi (`EventRoomLobbyScreen`) + kalıcı `ActiveEventSession`; bağlama duyarlı "Etkinlik Kaydını Başlat" UI (`MapHubScreen`, `RouteCreateScreen`); çevrimdışı kuyruk + `eventDrafts` senkronizasyonunda idempotent anında `+10 offroadCredits` tanımlama (`EventRoomService`, lider taslağı silse dahi kredi geri alınmaz); `LeaderMergeMapScreen` üzerinde ortalama almadan çoklu polyline seçimi -> `routes` (`visibility: "public"`, `groupId: ""`) yayını ve **50 metre mekansal pin kümeleme (`EventPinCluster`)** karşılaştırmalı onayı -> `publicPins` | `event_room.dart`, `active_event_session.dart`, `event_room_service.dart`, `event_room_lobby_screen.dart`, `leader_merge_map_screen.dart`, `main_shell.dart`, `map_hub_screen.dart`, `route_create_screen.dart`, `events_hub_screen.dart`, `event_detail_screen.dart`, `profile_edit_screen.dart`, `firestore.rules`, `firestore.indexes.json` | Orta | Tamamlandi
- 2026-12-01 | Faz 5 — Garaj Kapasite Matrisi <-> Rota Uyumu: Rota kayıt ve düzenleme ekranlarında zorluk (`Kolay/Orta/Zor/Ekstrem`), önerilen lastik (`A/T`, `M/T`, `Extreme`), `4L` ve `Vinç` gereksinimi ile garajdan kaydeden araç seçimi; etiketsiz rotalarda dahi saha POI'lerinden (`mud`, `rocky`, `quick_risk`) akıllı zemin çıkarımı (`GarageRouteCompatibility`); Keşif kartlarında `GarageCompatibilityBadge` ve rota detayında kullanıcının garajındaki araçlarla anlık karşılaştırmalı `GarageCompatibilityCard` | `garage_route_compatibility.dart`, `garage_compatibility_card.dart`, `route_create_screen.dart`, `local_route_edit_screen.dart`, `course_explore_detail_screen.dart`, `map_hub_screen.dart` | Dusuk | Tamamlandi
- 2026-12-01 | Faz 4 — Doğa koruma odaklı %100 uygulama içi kontrollü bölge dışı paylaşım: Dışarıya GPX dosyası çıkarmadan `private` (Hassas Nokta), `city` (İl İçi Keşif) ve `shared_pass` (Sadece Davetli Ekip) görünürlük modları; 6 haneli süreli (48s/7g/süresiz), kişi kotalı ve anında iptal edilebilir (`Revoke`) Paylaşım Bileti (`RouteShareService`); `MapHubScreen` üzerinde Kod Gir + Benimle Paylaşılanlar listesi; farklı ilden gelen ekipler için Etkinlik Misafir Davet Kodu + bağlı rota otomatik geçişi; kötü niyetli il taramasına karşı 30 günlük `cityChangedAt` koruması ve sunucu tarafı `firestore.rules` süre/iptal doğrulaması | `route_share_pass.dart`, `route_share_service.dart`, `route_share_sheets.dart`, `course_bundle.dart`, `route_doc.dart`, `route_repository.dart`, `user_profile.dart`, `user_repository.dart`, `public_event.dart`, `events_repository.dart`, `events_hub_screen.dart`, `event_detail_screen.dart`, `route_create_screen.dart`, `local_route_edit_screen.dart`, `course_explore_detail_screen.dart`, `course_route_map_screen.dart`, `map_hub_screen.dart`, `firestore.rules`, `firestore.indexes.json` | Orta | Tamamlandi
- 2026-12-01 | Faz 3 — İki katmanlı Checkpoint mimarisi, kesinti kurtarma ve mevcut rotaya ekleme: `RouteCheckpoint` modeli + eski rotalar için sanal CP üretimi ve kopuk etap ayrımı (`CheckpointUtils`); her 250m'de otomatik CP + anlık disk taslağı (`RecordingDraftStore`) ve Keşfet/kayıt açılışında çökme kurtarma kartı; kayıt esnasında hatalı son CP budama + aracın konumunu doğrulanmış CP yapıp devam etme (kuş uçuşu çizgi korumasıyla); `LocalRouteEditScreen` canlı önizlemeli CP budama ve mevcut rotanın üstüne kayda devam etme (`initialExtendBundle`) | `route_checkpoint.dart`, `checkpoint_utils.dart`, `recording_draft_store.dart`, `course_bundle.dart`, `route_doc.dart`, `route_repository.dart`, `route_create_screen.dart`, `local_route_edit_screen.dart`, `course_route_map_screen.dart`, `course_explore_detail_screen.dart`, `map_hub_screen.dart` | Orta | Tamamlandi
- 2026-12-01 | Faz 2 — Arka plan kayıt dayanıklılığı ve kabin ergonomisi: Android `FOREGROUND_SERVICE_LOCATION` + `WAKE_LOCK` + bildirimli kesintisiz GPS (`FieldLocationSettings`), ekran açık tutma (`ScreenWakeService` / `MainActivity.kt`), gerçek Duraklat/Devam Et + canlı sayaç + mola düşümü, sarsıntılı sürüş için tek dokunuş Hızlı Pin çubuğu (`junction`, `camp_water` dahil), takip ekranında Heading-Up kokpit kamerası + Hız/Rakım/Kalan km HUD + Ters Yön dönüş modu ve Kurtarma/SOS konum paylaşım kartı (`SosLocationSheet`) | `AndroidManifest.xml`, `MainActivity.kt`, `Info.plist`, `screen_wake_service.dart`, `field_location_settings.dart`, `sos_location_sheet.dart`, `route_poi.dart`, `route_create_screen.dart`, `course_route_map_screen.dart`, `live_map_screen.dart`, `local_route_edit_screen.dart`, `course_explore_detail_screen.dart` | Orta (Android izinleri eklendi) | Tamamlandi
- 2026-11-30 | Faz 1 — Kayıt güvenliği, paylaşım onarımı ve harita katmanları: tekil taslak ID + `_isSaving` kilidi + yerel-öncelikli hızlı kayıt + `PopScope`; `routes` tam paket indirme (`routePois` + `recordingDurationSeconds` + açıklama) ve `createdAt`/`likeCount` korunumu; reaktif `watchCityRoutes` + hata kartı; `MainShell` açılış/resume otomatik senkron + yerel kartlarda bulut rozeti; tüm haritalarda Standart/Arazi/Uydu katman seçici; `firestore.rules` rota sahibi okuma izni | `course_bundle.dart`, `route_doc.dart`, `route_repository.dart`, `route_sync_service.dart`, `user_course_repository.dart`, `route_create_screen.dart`, `local_route_edit_screen.dart`, `map_hub_screen.dart`, `course_explore_detail_screen.dart`, `course_route_map_screen.dart`, `live_map_screen.dart`, `main_shell.dart`, `map_type_selector_button.dart`, `firestore.rules`, `FEATURE_LEDGER.md` | Orta (`firestore.rules` deploy önerilir) | Tamamlandi
- 2026-04-05 | Play yayın 1.1.3 (versionCode 15), AAB `offnav-app-release1.1.3.aab` — Keşif: kartta indir ikonu; topluluk rotası `isUserRecordedRoute` düzeltmesi; detayda indirildiyse “Haritada aç”; haritada yerel paket yoksa Firestore/katalog yedeği; `addDownload` önce yerel paket | `pubspec.yaml`, `map_hub_screen.dart`, `course_explore_detail_screen.dart`, `course_route_map_screen.dart`, `user_course_repository.dart`, `admin_hub_screen.dart` | Orta (Play upload) | Tamamlandi
- 2026-04-02 | Play yayın 1.1.1 (versionCode 13), AAB `offnav-app-release1.1.1.aab` — garaj ATV/UTV lastik akışı (ön+arka `21x10-12`, Kar/Çamur/Yazlık) | `pubspec.yaml`, `vehicle.dart`, `vehicle_form_screen.dart`, `vehicle_detail_screen.dart`, `garage_screen.dart`, `FEATURE_LEDGER.md` | Orta (Play upload) | Tamamlandi
- 2026-04-02 | Garaj: ATV/UTV ön+arka lastik (`21x10-12`), lastik tipi Kar/Çamur/Yazlık; `Vehicle.tireSizeFront`/`tireSizeRear` | `vehicle.dart`, `vehicle_form_screen.dart`, `vehicle_detail_screen.dart`, `garage_screen.dart` | Dusuk (Firestore yeni alanlar) | Tamamlandi
- 2026-04-02 | Play yayın 1.1.0 (versionCode 12), AAB `offnav-app-release1.1.0.aab` — sürüm 1.1.x: keşif kartında yorumlar yalnızca Firestore; rota beğeni (`likes` + `likeCount`); detayda yorum kaydırma + gerçek beğeni; Parkurlarım kompakt kart + önce bilgi ekranı; `LocalRouteEditScreen` (POI not/kategori); amatör Parkurlarım kotası 5; etkinlik düzenle (organizatör + `updateEvent`); admin listelerde satıra dokununca ilgili detay | `pubspec.yaml`, `membership_plan.dart`, `firestore.rules`, `route_repository.dart`, `route_doc.dart`, `course_bundle.dart`, `course_explore_detail_screen.dart`, `map_hub_screen.dart`, `local_route_edit_screen.dart`, `events_repository.dart`, `event_create_screen.dart`, `event_detail_screen.dart`, `admin_hub_screen.dart`, `course_route_metrics.dart` | Orta (Play upload; rules deploy) | Tamamlandi
- 2026-04-02 | Play yayın 1.0.10 (versionCode 11), AAB `offnav-app-release1.0.10.aab` — yorumlar (yaz/düzenle/sil) + admin yorum moderasyonu; yerel rota düzenleme + zorunlu tam paket rota senkron; uygulama içi takip HUD | `pubspec.yaml`, `firestore.rules`, `firestore.indexes.json`, `route_repository.dart`, `route_sync_service.dart`, `admin_hub_screen.dart`, `course_explore_detail_screen.dart`, `map_hub_screen.dart`, `course_route_map_screen.dart` | Orta (Play upload + rules/index deploy) | Tamamlandi
- 2026-04-01 | Play yayın 1.0.9 (versionCode 10), AAB `offnav-app-release1.0.9.aab` — AdMob üretim: `admob_ad_units.dart` + manifest `ADMOB_APP_ID` (`local.properties`); release’de gerçek geçiş/ödüllü birimleri | `pubspec.yaml`, `ads_service.dart`, `admob_ad_units.dart`, `android/app/build.gradle.kts` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | Play yayın 1.0.8 (versionCode 9), AAB `offnav-app-releasev1.0.8.aab` — keşif/detay rota şema önizleme (`RoutePolylinePreview`), kahraman bandı gölge + dokunma ölçeği | `pubspec.yaml`, `route_polyline_preview.dart`, `map_hub_screen.dart`, `course_explore_detail_screen.dart` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | Play yayın 1.0.7 (versionCode 8), AAB `offnav-app-releasev1.0.7.aab` — rota süre düzeltmeleri | `pubspec.yaml` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | Rota süre: kayıtta yedek hesaplama + keşifte `effectiveRecordingSecondsForDisplay` (eski JSON polyline tahmini) | `route_create_screen`, `course_route_metrics`, `map_hub_screen` | Dusuk | Tamamlandi
- 2026-04-01 | Play yayın 1.0.6 (versionCode 7), AAB `offnav-app-releasev1.0.6.aab` — rota süresi + keşif UI | `pubspec.yaml` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | GPS rota: `recordingDurationSeconds` + keşif/detay süre etiketi (`formatRecordingDurationLabel`) | `course_bundle`, `route_create_screen`, `course_route_metrics`, `map_hub_screen` | Dusuk | Tamamlandi
- 2026-04-01 | Keşif: yerel rota kartları demo ile aynı UI + detay `CourseExploreDetailScreen` (Haritada aç, indirme yok) | `map_hub_screen`, `course_explore_detail_screen`, `course_route_metrics.dart` | Dusuk | Tamamlandi
- 2026-04-01 | Play yayın 1.0.5 (versionCode 6) — rota kaydı / Keşif / Parkurlarım senkron | `pubspec.yaml` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | GPS rota kaydi: Parkurlarım Firestore senkron + Keşif’te yerel rotalar; demo kartlar aciklamasi | `route_create_screen`, `user_course_repository`, `course_local_store`, `map_hub_screen`, `FEATURE_LEDGER.md` | Orta (Firestore myCourses) | Tamamlandi
- 2026-04-01 | feature-impact-guard + ledger: her islemde okuma / matris is akisi netlestirildi | `.cursor/rules/feature-impact-guard.mdc`, `docs/FEATURE_LEDGER.md` | Dusuk | Tamamlandi
- 2026-04-01 | Play yayın 1.0.4 (versionCode 5) — etkinlik/şehir güncellemesi | `pubspec.yaml` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | Firestore `firebase deploy --only firestore` (rules + indexes `publicEvents` cityId/status/startAt); şehir eksikse Garaj/Keşfet banner + profil kutu | `firestore.indexes.json`, `city_profile_hint_banner.dart`, `garage_screen`, `map_hub_screen`, `profile_edit_screen` | Orta | Tamamlandi
- 2026-04-01 | Etkinlik hub/oluştur/detay: şehir filtresi, harita buluşma, imkânlar, katılımcı listesi, rules | `events_*`, `register_screen`, `profile_edit_screen`, `firestore.rules`, `FEATURE_LEDGER.md` | Orta (rules deploy) | Tamamlandi
- 2026-04-01 | Play yayin sürümü 1.0.3 (versionCode 4) | `pubspec.yaml` | Orta (Play upload) | Tamamlandi
- 2026-04-01 | Firestore rules prod deploy (`firebase deploy --only firestore:rules`, proje offnav-9c214) | `firestore.rules` | Yuksek (tum istemciler) | Tamamlandi
- 2026-04-01 | FEATURE_LEDGER: publicEvents/deploy notu, kritik alanlar, etki matrisi tamamlandi | `docs/FEATURE_LEDGER.md` | Dusuk | Tamamlandi
- 2026-04-01 | Etkinlikler menusu ve Firestore publicEvents geri eklendi | `main_shell.dart`, `lib/screens/events/*`, `events_repository.dart`, `public_event.dart`, `firestore.rules`, `membership_plan.dart` | Orta (rules deploy + index) | Tamamlandi
- 2026-04-01 | Rota kaydi otomatik GPS + POI (`routePois`, harita gosterimi) | `route_create_screen.dart`, `route_poi.dart`, `course_bundle.dart`, `course_route_map_screen.dart` | Orta (on plan konum; arka plan yok) | Tamamlandi
- 2026-04-01 | Rota olustur ekrani (nokta ekle, kaydet, yerel paket) | `route_create_screen.dart`, `encoded_polyline.dart`, `course_local_store.dart`, `map_hub_screen.dart` | Orta (yerel dosya; Firestore listesinde gorunmez) | Tamamlandi
- 2026-04-01 | Play upload icin surum kodu arttirildi (versionCode) | `pubspec.yaml` | Orta (yanlis kodda yukleme reddi) | Tamamlandi
- 2026-04-01 | Reklam sistemi geri eklendi (interstitial + rewarded) | `pubspec.yaml`, `AndroidManifest.xml`, `lib/services/ads_service.dart`, `lib/screens/profile_edit_screen.dart`, `lib/data/user_repository.dart`, `lib/data/user_course_repository.dart`, `lib/models/user_profile.dart`, `lib/screens/map/map_hub_screen.dart`, `lib/screens/map/map_catalog_sheet.dart`, `lib/main.dart` | Yuksek (Play beyan + kota etkisi) | Tamamlandi
- 2026-04-01 | Release signing eski upload key'e geri cekildi | `android/key.properties` | Yuksek (Play upload) | Tamamlandi

## 6) Yol Haritasi (Siradaki Planlar)

Uygulama sırası (detaylar `docs/saha_ve_paylasim_yol_haritasi.md` ve `docs/event_future_plan.md`):

1. **Faz 1 — Kayıt Güvenliği, Paylaşım Onarımı ve Harita Katmanları (TAMAMLANDI):** Çoklu kayıt kilidi + yerel-öncelikli kayıt, `PopScope`, `routes` tam paket (`routePois` + süre) indirme/senkron onarımı, Standart/Arazi/Uydu katman seçici.
2. **Faz 2 — Arka Plan Kayıt Dayanıklılığı ve Kabin Ergonomisi (TAMAMLANDI):** Android Foreground Service + Wakelock, gerçek Pause/Resume, Hızlı Pin çubuğu, Heading-Up + Rakım/Hız HUD, Ters Yön takip, Kurtarma/SOS konum paylaşımı.
3. **Faz 3 — Checkpoint Mimarisi ve Kayda Devam Et (TAMAMLANDI):** 250–300m otomatik + doğrulanmış checkpoint, disk taslağı ile kesinti kurtarma, hatalı son checkpoint budama, mevcut rotanın üstüne kayda devam etme.
4. **Faz 4 — %100 Uygulama İçi Kontrollü Bölge Dışı Paylaşım:** Dışarı `.gpx` vb. dosya çıkarmadan tüm paylaşımın uygulama içinde tutulması; doğa koruma odaklı `private`/`city`/`shared_pass` görünürlük, bölge dışı ekipler için QR/6 haneli süreli-limitli Paylaşım Bileti + etkinlik misafir geçişi ve yeniden paylaşım kilidi.
5. **Faz 5 — Garaj Matrisi ile Rota Uyumu:** Araç donanımı (lastik, vinç, kilit) ile rota zorluk/işaret eşleştirmesi.
6. **Faz 6 — `event_future_plan` (`docs/event_future_plan.md`):** Grup Etkinlik Odası, `eventDrafts`, Offroad Kredisi ve Lider Harita/Pin Moderasyonu.


