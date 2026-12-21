import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/dictation_model.dart';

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
}
