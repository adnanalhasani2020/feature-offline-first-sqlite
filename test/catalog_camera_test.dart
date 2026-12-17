import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/catalog_camera.dart';

void main(){
  test('scanner preserves leading zeros and accepts native product codes only',(){
    expect(normalizeCatalogBarcode('001234567890'), '001234567890');
    expect(normalizeCatalogBarcode('  ABC-123  '), 'ABC-123');
    expect(normalizeCatalogBarcode('https://example.org/product'),isNull);
    expect(normalizeCatalogBarcode('123 456'),isNull);
    expect(normalizeCatalogBarcode('a'*65),isNull);
    expect(normalizeCatalogBarcode(''),isNull);
    expect(normalizeCatalogBarcode(null),isNull);
  });
}
