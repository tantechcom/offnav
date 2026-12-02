# OffNav — macOS iOS build + Cursor Remote Tunnel

Bu rehber, **Windows (geliştirme)** + **Mac (iOS derleme)** iş bölümünü kurar. Cursor’da VS Code’un `Remote - Tunnels` eklentisi yok; bunun yerine **`cursor tunnel` CLI** kullanılır.

## Mimari (özet)

```text
[Windows — Cursor istemci]  ──tunnel──►  [Mac — cursor tunnel + Flutter/Xcode]
         │                                        │
         └─ Agent / kod düzenleme                 └─ flutter build ios, pod install, imza
```

Repo: `https://github.com/tantechcom/offnav.git`  
Flutter proje kökü: `offnav/` (iOS: `offnav/ios/`)  
Bundle ID: `com.offnav.offnav`

---

## Aşama 1 — Mac’te ön koşullar (sizin adımlarınız)

Mac’te **Terminal** açın ve sırayla doğrulayın:

### 1.1 Araçlar

```bash
xcode-select -p
# yoksa: xcode-select --install

xcodebuild -version
# Xcode 15+ önerilir; App Store’dan tam Xcode kurulu olmalı (sadece CLI Tools yetmez)

git --version
```

### 1.2 Flutter

```bash
flutter --version
# Örn. 3.50.x (Mac) — Windows’tan birkaç minör fark genelde sorun değil; takılırsanız FVM ile hizalayın.
```

Kurulum yoksa: [https://docs.flutter.dev/get-started/install/macos](https://docs.flutter.dev/get-started/install/macos)

```bash
flutter doctor -v
```

**Beklenen:** iOS toolchain yeşil; CocoaPods uyarısı varsa:

```bash
sudo gem install cocoapods
# veya: brew install cocoapods
```

### 1.3 Repo’yu Mac’e alın

**Yol A — Cursor (önerilen):**

1. Mac’te Cursor → **File → New Window**
2. **Clone Git Repository** (veya Command Palette: `Git: Clone`)
3. URL: `https://github.com/tantechcom/offnav.git`
4. Hedef klasör seçin → klon bitince **Open**
5. Workspace kökü: klonun içindeki **`offnav/`** klasörünü açın (`pubspec.yaml` burada)
6. Entegre terminal: `flutter pub get`

**Yol B — Terminal:**

```bash
cd ~/Developer
git clone https://github.com/tantechcom/offnav.git
cd offnav/offnav
flutter pub get
```

Tunnel’da **Open Folder** yolu, Cursor’da açtığınız `offnav/offnav` ile aynı olmalı.

### 1.4 Google Maps iOS anahtarı (zorunlu)

Android’de `android/local.properties` içindeki `MAPS_API_KEY` ile **aynı veya iOS için ayrılmış** bir Google Maps API anahtarı kullanın (iOS kısıtlamalı key önerilir).

```bash
cp ios/Flutter/Secrets.xcconfig.example ios/Flutter/Secrets.xcconfig
# Secrets.xcconfig içinde GMS_API_KEY=... doldurun (commit etmeyin)
```

`Info.plist` anahtarı `$(GMS_API_KEY)` ile bu dosyadan okur.

### 1.5 Apple imzalama (ilk build için)

1. `open ios/Runner.xcworkspace` (`.xcodeproj` değil)
2. **Runner** hedefi → **Signing & Capabilities**
3. **Team**: Apple Developer hesabınızı seçin
4. Bundle Identifier: `com.offnav.offnav` (değiştirmeyin, App Store ile uyumlu kalsın)

İlk kez fiziksel cihazda deneyecekseniz cihazı USB ile ekleyip **Trust** verin.

### 1.6 CocoaPods

```bash
cd ios
pod install
cd ..
flutter build ios --no-codesign
```

Hata yoksa iOS toolchain hazırdır.

---

## Aşama 2 — Mac’te Cursor Tunnel (sizin adımlarınız)

Tunnel **Mac’te** çalışır; Windows’tan bağlanırsınız.

### 2.1 Cursor Mac kurulumu

- [https://cursor.com](https://cursor.com) — Mac sürümü, mümkünse Windows ile **aynı Cursor sürümü**

```bash
cursor --version
```

### 2.2 İlk tunnel oturumu (etkileşimli)

```bash
cursor tunnel --accept-server-license-terms --name offnav-mac
```

- Tarayıcıda GitHub veya Microsoft ile giriş isteyebilir — **tunnel hesabı Windows Cursor ile aynı** olmalı
- Çıktıda makine adı: `offnav-mac` (veya verdiğiniz `--name`)

**Uyku:** Mac uyuyunca tunnel kopar. Kalıcı kullanım için:

```bash
# Seçenek A — servis (önerilen, Mac mini vb.)
cursor tunnel service install

# Seçenek B — terminal açık kalsın
cursor tunnel --no-sleep --accept-server-license-terms --name offnav-mac
```

Sistem ayarı (isteğe bağlı, masaüstü Mac):

```bash
sudo pmset -a sleep 0 displaysleep 10
```

Durum kontrolü:

```bash
cursor tunnel status
```

### 2.3 Tunnel’ı yeniden başlatma / temizlik

```bash
cursor tunnel kill
cursor tunnel restart
cursor tunnel prune   # kullanılmayan sunucuları temizler
```

---

## Aşama 3 — Windows’ta bağlantı (sizin adımlarınız)

### 3.1 Tunnel ile bağlan

1. Cursor’u Windows’ta açın
2. `Ctrl+Shift+P` → **Remote-Tunnels: Connect to Tunnel…** (veya sol alt **Remote** menüsü)
3. Giriş yaptığınız hesapla **`offnav-mac`** makinesini seçin
4. **Open Folder** → Mac’teki proje yolu, örn. `/Users/KULLANICI/Developer/offnav/offnav`

İlk bağlantıda remote extension host kurulumu 1–2 dk sürebilir.

### 3.2 Alternatif: Aynı LAN / Tailscale → Remote SSH

Mac’e doğrudan SSH varsa (aynı ağ, Tailscale, vb.):

Windows `~/.ssh/config` örneği:

```sshconfig
Host offnav-mac
    HostName 192.168.x.x
    User mac-kullanici-adiniz
    IdentityFile ~/.ssh/id_ed25519
    ServerAliveInterval 30
```

`Ctrl+Shift+P` → **Remote-SSH: Connect to Host…** → `offnav-mac`

> Forum notu: VS Code’un `ms-vscode.remote-server` / “Remote Tunnel” eklentisi Cursor’da yok. SSH veya `cursor tunnel` kullanın.

---

## Aşama 4 — Ortak geliştirme akışı

| Görev | Makine |
|--------|--------|
| Dart/Flutter kodu, Agent | Tunnel/SSH üzerinden Mac workspace **veya** Windows + git push |
| `flutter analyze`, `flutter test` | Her iki tarafta |
| `pod install`, `flutter build ios` | **Yalnızca Mac** |
| Android release | Windows (mevcut akışınız) |

Önerilen senkron:

```bash
# Mac (tunnel terminali)
cd ~/Developer/offnav/offnav
git pull
flutter pub get
cd ios && pod install && cd ..
```

---

## Aşama 5 — Release build komutları (Mac)

```bash
# Simulator
flutter run -d ios

# Release IPA / archive öncesi
flutter build ipa
# veya Xcode: Product → Archive
```

---

## Sık sorunlar

| Belirti | Çözüm |
|--------|--------|
| Harita boş / crash | `ios/Flutter/Secrets.xcconfig` içinde `GMS_API_KEY` |
| Signing hatası | Xcode → Runner → Team + Automatic Signing |
| Pod hatası | `cd ios && pod repo update && pod install` |
| Tunnel “Opening Remote” takılı | Mac’te `cursor tunnel kill` + yeniden başlat; Cursor sürümlerini eşitle |
| WebSocket 1006 | Aynı hesapla login; firewall; Mac uyku kapalı |

---

## Windows tarafında hazır olanlar

- `cursor tunnel` CLI mevcut (`cursor tunnel --help`)
- Proje GitHub’da: `tantechcom/offnav`
- iOS `Secrets.xcconfig.example` şablonu eklendi
- `Info.plist` → `GMSApiKey` = `$(GMS_API_KEY)`

Mac’te Aşama 1–2 tamamlandığında haber verin; birlikte ilk tunnel bağlantısı ve `flutter build ios` doğrulamasına geçeriz.