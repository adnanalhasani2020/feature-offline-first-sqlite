import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/main.dart';
import 'package:matjari_merchant/chat/odoo_discuss.dart';

void main() {
  test('origin validation rejects insecure remote servers and credentials', () {
    expect(validatedOrigin('https://example.org').host, 'example.org');
    expect(validatedOrigin('http://127.0.0.1:8069').port, 8069);
    expect(() => validatedOrigin('http://example.org'), throwsA(isA<ChatFailure>()));
    expect(() => validatedOrigin('https://user:pass@example.org'), throwsA(isA<ChatFailure>()));
    expect(() => validatedOrigin('https://example.org/path'), throwsA(isA<ChatFailure>()));
  });
  test('message HTML is converted to inert text', () {
    expect(plainBody('<p>أهلاً &amp; مرحباً</p><script>bad()</script>'), 'أهلاً & مرحباً');
    expect(plainBody(false), '');
  });
  testWidgets('Arabic login screen is visible', (tester) async {
    await tester.pumpWidget(const MerchantApp());
    await tester.pumpAndSettle();
    expect(find.text('متجري | المحادثات'), findsOneWidget);
    expect(find.text('عنوان الخادم HTTPS'), findsOneWidget);
    expect(find.text('دخول'), findsOneWidget);
  });
}
