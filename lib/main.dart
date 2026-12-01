import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'services/ads_service.dart';
import 'screens/auth_gate.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await AdsService.instance.initialize();
  } catch (e, st) {
    debugPrint('Firebase başlatılamadı: $e\n$st');
    runApp(OffNavBootstrapError(message: '$e'));
    return;
  }
  runApp(const OffNavApp());
}

class OffNavApp extends StatelessWidget {
  const OffNavApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'OffNav',
      debugShowCheckedModeBanner: false,
      theme: buildOffNavTheme(),
      home: const AuthGate(),
    );
  }
}

/// `firebase_options.dart` içinde REPLACE_* değerleri kaldığında veya yapılandırma
/// eksik olduğunda kullanıcıya gösterilir.
class OffNavBootstrapError extends StatelessWidget {
  const OffNavBootstrapError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.scaffold,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Firebase yapılandırması',
                  style: TextStyle(
                    color: AppColors.onDark,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Uygulama Firebase\'e bağlanamadı. `offnav` klasöründe şunu çalıştırın:\n\n'
                  '  dart pub global activate flutterfire_cli\n'
                  '  flutterfire configure\n\n'
                  'Ardından oluşan `lib/firebase_options.dart` dosyası ile bu projeyi güncelleyin. '
                  'Firebase Console’da E-posta/Şifre ile oturum açmayı etkinleştirin.',
                  style: TextStyle(
                    color: AppColors.label.withValues(alpha: 0.95),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.onDark,
                    fontSize: 12,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
