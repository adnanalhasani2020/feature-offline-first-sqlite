import 'package:flutter_test/flutter_test.dart';
import '../lib/chat/merchant_operations_page.dart';

void main(){
  test('operations refuses records outside the requested company or kind',(){
    final page={'company_id':2,'kind':'purchase','rows':[{'id':30},{'id':20}],'next_before_id':20};
    expect(operationsPage(page,2,null,kind:'purchase'),same(page));
    expect(()=>operationsPage(page,3,null,kind:'purchase'),throwsFormatException);
    expect(()=>operationsPage(page,2,null,kind:'bill'),throwsFormatException);
    expect(()=>operationsPage(page,2,30),throwsFormatException);
  });
  test('cursor validation rejects duplicate, reversed and stalled page ids',(){
    expect(()=>operationsPage({'company_id':2,'rows':[{'id':9},{'id':9}]},2,null),throwsFormatException);
    expect(()=>operationsPage({'company_id':2,'rows':[{'id':8}],'next_before_id':9},2,null),throwsFormatException);
    expect(()=>operationsPage({'company_id':2,'rows':[],'next_before_id':8},2,null),throwsFormatException);
    final lines={'company_id':2,'kind':'bill','rows':[{'id':10},{'id':11}],'next_after_id':11};
    expect(operationsPage(lines,2,8,ascending:true,kind:'bill'),same(lines));
    expect(()=>operationsPage(lines,2,10,ascending:true),throwsFormatException);
  });
}
