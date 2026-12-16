import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/main.dart';

void main() {
  testWidgets('Arabic merchant Discuss entry', (tester) async {
    await tester.pumpWidget(const MerchantApp());
    await tester.pumpAndSettle();
    expect(find.text('متجري | المحادثات'), findsOneWidget);
  });
}
