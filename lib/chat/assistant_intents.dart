/// Local interpretation only. Product IDs, prices and units always come from Odoo.
String simplifyArabic(String text) {
  var value = text.trim().toLowerCase().replaceAll(RegExp(r'[أإآٱ]'), 'ا')
      .replaceAll(RegExp(r'[\u064B-\u065Fـ]'), '').replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[؟?!.]+$'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  for (var i=0;i<10;i++) {
    value=value.replaceAll('٠١٢٣٤٥٦٧٨٩'[i],'$i').replaceAll('۰۱۲۳۴۵۶۷۸۹'[i],'$i');
  }
  return value;
}

String? balanceMerchant(String question) {
  final match = RegExp(r'^(?:كم (?:علي|لي|حسابي|باقي علي|رصيدي)|رصيدي|حسابي) (?:عند|عندي في|لدي|في|مع) (.+)$')
      .firstMatch(simplifyArabic(question));
  return match?.group(1);
}

class ShoppingHint {
  final String name, unit;
  final int quantity;
  const ShoppingHint(this.name, this.unit, this.quantity);
  String get label => [quantity.toString(), if(unit.isNotEmpty) unit, name].join(' ');
  bool matchesUnit(String actual) {
    String normalize(String u) => switch (simplifyArabic(u)) {
      'كجم'||'كيلو'||'كغ'||'كيلوجرام'||'كيلوغرام'||'kg'=>'kg',
      'حبة'||'حبه'||'حبات'=>'piece',
      'علب'||'علبة'||'علبه'=>'box',
      'لتر'||'لترات'=>'litre',
      'كرتون'||'كراتين'=>'carton',
      'كيس'||'اكياس'=>'bag',
      final other=>other,
    };
    return unit.isNotEmpty && normalize(unit)==normalize(actual);
  }
}

List<ShoppingHint> shoppingHints(String input) {
  const numbers={'واحد':1,'واحدة':1,'اثنين':2,'اثنان':2,'ثلاث':3,'ثلاثة':3,
    'اربع':4,'اربعة':4,'خمس':5,'خمسة':5,'ست':6,'ستة':6,'سبع':7,'سبعة':7,
    'ثمان':8,'ثمانية':8,'تسع':9,'تسعة':9,'عشر':10,'عشرة':10};
  const units={'كجم','كيلو','كغ','كيلوجرام','كيلوغرام','حبة','حبه','حبات','علبة','علبه','علب','لتر','لترات','كيس','اكياس','كرتون','كراتين'};
  const pairs={'كيلوين':'كيلو','كيلوان':'كيلو','علبتين':'علبة','حبتين':'حبة',
    'كيسين':'كيس','لترين':'لتر','كرتونين':'كرتون'};
  const singles={'كيلو','علبة','علبه','حبة','حبه','لتر','كيس','كرتون'};
  final text=input.trim().replaceFirst(RegExp(r'[؟?!.]+$'),'');
  final start=RegExp(r'^(?:[اأ]شتي|[اأ]ريد(?:\s+تفعلي)?|ابغى|[اأ]بغي|هات|[اأ]عطني|[اأ]عطيني|جيب لي|اطلب لي|[اأ]طلب)\s+');
  if(!start.hasMatch(text)||text.length>500)return const [];
  final starters={...numbers.keys,...pairs.keys,...singles}.map(RegExp.escape).join('|').replaceAll('ا','[اأإ]');
  final begins=r'(?=[0-9٠-٩۰-۹]|(?:'+starters+r')\s)';
  final parts=text.replaceFirst(start,'').split(RegExp(
    r'\s*[,،\n]+\s*(?:و\s*'+begins+r')?|\s+و\s*'+begins));
  if(parts.length>12)return const [];
  final result=<ShoppingHint>[];
  for(final part in parts){
    final words=part.trim().split(RegExp(r'\s+'));
    final first=simplifyArabic(words.first);
    final implied=pairs[first]??(singles.contains(first)?first:null);
    final quantity=implied!=null?(pairs.containsKey(first)?2:1):numbers[first]??(RegExp(r'^\d{1,5}$').hasMatch(first)?int.tryParse(first):null);
    if(quantity==null||quantity<1||words.length<2)return const [];
    words.removeAt(0);
    final unit=implied??(units.contains(simplifyArabic(words.first))?words.removeAt(0):'');
    final name=words.join(' ');
    if(name.isEmpty||name.length>100)return const [];
    result.add(ShoppingHint(name,unit,quantity));
  }
  return result;
}
