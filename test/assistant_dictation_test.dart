import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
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
  test('resume a partial model and reject corrupt contents before publishing',()async{
    final tmp=await Directory.systemTemp.createTemp('dictation');
    final server=await HttpServer.bind(InternetAddress.loopbackIPv4,0);
    addTearDown(()async{await server.close(force:true);await tmp.delete(recursive:true);});
    final ranges=<String?>[];
    server.listen((req)async{
      ranges.add(req.headers.value('range'));
      if(ranges.length==1){
        req.response.statusCode=206;
        req.response.headers.set('content-range','bytes 3-5/6');
        req.response.write('def');
      }else{req.response.write('invalid');}
      await req.response.close();
    });
    final model=DictationModel(directory:()async=>tmp,uri:Uri.http('127.0.0.1:${server.port}','/test'),
      expected:sha256.convert(utf8.encode('abcdef')).toString());
    await File('${tmp.path}/ggml-tiny.bin.part').writeAsString('abc');
    expect(await model.partial(),3);
    final file=await model.download((_,__){});
    expect(ranges.single,'bytes=3-');
    expect(await model.installed(),file);
    await model.remove();
    await expectLater(model.download((_,__){}),throwsFormatException);
    expect(await model.installed(),isNull);
    expect(await model.partial(),0);
  });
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
