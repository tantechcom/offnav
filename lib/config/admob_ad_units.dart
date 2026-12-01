/// AdMob **gerçek** reklam birim kimlikleri (yalnızca release derlemesinde kullanılır).
///
/// Debug / profile derlemelerinde Google’ın resmi test birimleri kullanılır; üstte
/// “Test reklam” yazması normaldir.
///
/// Play’e gerçek reklamla çıkmak için:
/// 1. [AdMob konsolunda](https://apps.admob.com/) uygulamanız için **Geçiş** ve **Ödüllü**
///    birimleri oluşturun.
/// 2. Aşağıdaki `ca-app-pub-.../...` değerlerini yapıştırın (Android için en az iki alan).
/// 3. `android/local.properties` içinde `ADMOB_APP_ID=ca-app-pub-XXXX~YYYY` olarak **aynı
///    AdMob uygulamasının** Uygulama kimliğini verin (varsayılan test `~3347511713` olmamalı).
///
/// Boş bırakılırsa: release’de reklam **yüklenmez** (test reklamı da gösterilmez; politika ihlali olmaz).
library;

const String kAdmobProdAndroidInterstitial =
    'ca-app-pub-2862075027785334/9774367133';
const String kAdmobProdAndroidRewarded =
    'ca-app-pub-2862075027785334/8348335907';
const String kAdmobProdIosInterstitial = '';
const String kAdmobProdIosRewarded = '';
