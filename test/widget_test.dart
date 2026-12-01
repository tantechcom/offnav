import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:offnav/screens/auth/login_screen.dart';

void main() {
  testWidgets('Giriş ekranı başlığı görünür', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LoginScreen()),
    );
    expect(find.text('OffNav'), findsOneWidget);
    expect(find.text('Giriş yap'), findsOneWidget);
  });
}
