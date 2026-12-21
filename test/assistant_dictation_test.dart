import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_dictation.dart';
import 'package:matjari_merchant/chat/dictation_model.dart';

class _Ready extends DictationModel {
  @override Future<String?> installed()async=>'local';
  @override Future<int> partial()async=>0;
}
class _Voice implements VoiceInput {
  final stream=StreamController<Uint8List>.broadcast();
  bool allowed=true;
  int starts=0,stops=0;
  @override Future<bool> permission()async=>allowed;
  @override Future<Stream<Uint8List>> start()async{starts++;return stream.stream;}
  @override Future<void> stop()async{stops++;}
  @override Future<void> dispose()async{await stream.close();}
}
void main(){
  testWidgets('dictation checks permission, discards cancelled audio and returns only the draft',(tester)async{
    final input=_Voice()..allowed=false;
    int runs=0;
    String? draft;
    await tester.pumpWidget(MaterialApp(home:Builder(builder:(context)=>Scaffold(
      body:TextButton(onPressed:()async{
        draft=await Navigator.push<String>(context,MaterialPageRoute(builder:(_)=>AssistantDictation(
          model:_Ready(),input:input,transcribe:(path,bytes)async{
            runs++;
            expect(path,'local');
            expect(bytes.length,16000);
            return ' كيلو سكر ';
          })));
      },child:const Text('فتح'))))));
    Future<void> tap(String label)async{
      await tester.tap(find.text(label));await tester.pumpAndSettle();
    }
    await tap('فتح');
    await tap('بدء التسجيل');
    expect(input.starts,0);
    input.allowed=true;
    await tap('بدء التسجيل');
    await tap('إلغاء التسجيل');
    expect(runs,0);
    await tap('بدء التسجيل');
    input.stream.add(Uint8List(16000));
    await tester.pump();
    await tap('تحويل إلى مسودة');
    expect(input.stops,2);
    expect(runs,1);
    expect(draft,'كيلو سكر');
  });
}
