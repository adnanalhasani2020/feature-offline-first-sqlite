import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matjari_merchant/chat/assistant_dictation.dart';

class _Permission implements VoiceInput {
  @override Future<bool> permission() async=>true;
  @override Future<Stream<Uint8List>> start() async=>throw UnsupportedError('unexpected fallback');
  @override Future<void> stop() async{}
  @override Future<void> dispose() async{}
}

void main(){
  for(final lock in [false,true]){
    testWidgets('inline draft, lock=$lock',(tester)async{
      const channel=MethodChannel('matjari/inline_speech');
      final messenger=tester.binding.defaultBinaryMessenger;
      final draft=TextEditingController(text:'أريد');
      final reply=Completer<String>();
      int stops=0;
      int? id;
      messenger.setMockMethodCallHandler(channel,(call)async{
        if(call.method=='listen'){id=call.arguments as int;return reply.future;}
        if(call.method=='stop'){stops++;reply.complete('علبة عصير');}
        return null;
      });
      addTearDown((){messenger.setMockMethodCallHandler(channel,null);draft.dispose();});
      await tester.pumpWidget(MaterialApp(home:Scaffold(body:Center(child:InlineDictation(
        controller:draft,voiceInput:_Permission(),onActive:(_){})))));
      final button=find.byType(InlineDictation);
      final touch=await tester.startGesture(tester.getCenter(button));
      await tester.pump();
      expect(id,isNotNull);
      await messenger.handlePlatformMessage(channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('partial/$id','علبة')),(_){});
      await tester.pump();
      expect(draft.text,'أريد علبة');
      if(lock)await touch.moveBy(const Offset(0,-65));
      await touch.up();
      await tester.pump();
      if(lock){
        expect(stops,0);
        await tester.tap(button);
      }
      await tester.pumpAndSettle();
      expect(stops,1);
      expect(draft.text,'أريد علبة عصير');
    });
  }
}
