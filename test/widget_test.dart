import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/main.dart';

void main() {
  testWidgets('Arabic merchant account entry', (tester) async {
    await tester.pumpWidget(const MerchantApp());
    await tester.pumpAndSettle();
    expect(find.text('إنشاء حساب'), findsOneWidget);
  });
}
