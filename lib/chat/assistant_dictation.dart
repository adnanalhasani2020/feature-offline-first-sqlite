import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:matjari_whisper/matjari_whisper.dart';
import 'package:record/record.dart';
import 'dictation_model.dart';

abstract interface class VoiceInput {
  Future<bool> permission();
  Future<Stream<Uint8List>> start();
  Future<void> stop();
  Future<void> dispose();
}

class _Microphone implements VoiceInput {
  final _audio=AudioRecorder();
  @override Future<bool> permission()=>_audio.hasPermission();
  @override Future<Stream<Uint8List>> start()=>_audio.startStream(const RecordConfig(
    encoder:AudioEncoder.pcm16bits,sampleRate:16000,numChannels:1));
  @override Future<void> stop()async{await _audio.stop();}
  @override Future<void> dispose()=>_audio.dispose();
}

class AssistantDictation extends StatefulWidget {
  final DictationModel? model;
  final VoiceInput? input;
  final Future<String> Function(String,Uint8List) transcribe;
  const AssistantDictation({super.key,this.model,this.input,this.transcribe=transcribeArabic});
  @override State<AssistantDictation> createState()=>_AssistantDictationState();
}

enum _Phase { checking,missing,loading,ready,starting,recording,decoding,unsupported }
class _AssistantDictationState extends State<AssistantDictation> with WidgetsBindingObserver {
  late final model=widget.model??DictationModel();
  late final mic=widget.input??_Microphone();
  final audio=BytesBuilder();
  StreamSubscription<Uint8List>? subscription;
  Timer? timer;
  _Phase phase=_Phase.checking;
  String? path,error;
  int received=0,seconds=0,epoch=0;
  int? total;
  bool active=true;
  static const limit=20*32000;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    active=state==AppLifecycleState.resumed;
    if(!active&&phase==_Phase.recording)finish(discard:true);
    if(!active&&phase==_Phase.decoding){
      epoch++;
      setState((){phase=_Phase.ready;error='توقف الإملاء عند مغادرة التطبيق.';});
    }
    if(state==AppLifecycleState.paused&&phase==_Phase.starting){
      epoch++;
      setState(()=>phase=_Phase.ready);
    }
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    epoch++;
    timer?.cancel();
    model.cancel();
    subscription?.cancel();
    audio.clear();
    mic.dispose();
    super.dispose();
  }
  Future<void> check()async{
    if(widget.input==null&&!canDictate()){setState(()=>phase=_Phase.unsupported);return;}
    try{
      path=await model.installed();
      received=await model.partial();
      if(mounted)setState(()=>phase=path==null?_Phase.missing:_Phase.ready);
    }catch(_){if(mounted)setState((){phase=_Phase.missing;error='تعذّر فحص مساحة التخزين.';});}
  }
  Future<void> download()async{
    setState((){phase=_Phase.loading;error=null;total=null;});
    try{
      path=await model.download((n,size){
        if(mounted&&(n-received>=256*1024||n==size||n<received))setState((){received=n;total=size;});
      });
      if(mounted)setState(()=>phase=_Phase.ready);
    }catch(e){
      try{received=await model.partial();}catch(_){received=0;}
      if(mounted)setState((){
        phase=_Phase.missing;
        error=e is FormatException?'تعذّر التحقق من سلامة النموذج. أعد التنزيل.':
          'توقف التنزيل. تحقق من الاتصال والمساحة ثم تابع.';
      });
    }
  }
  Future<void> start()async{
    if(!active||phase!=_Phase.ready||path==null)return;
    final token=++epoch;
    setState((){phase=_Phase.starting;error=null;seconds=0;});
    try{
      final allowed=await mic.permission();
      if(!mounted||token!=epoch)return;
      if(!allowed||!active){
        setState((){phase=_Phase.ready;error=allowed?'اضغط للتسجيل مجددًا.':'اسمح بالميكروفون من إعدادات التطبيق.';});
        return;
      }
      final stream=await mic.start();
      if(!mounted)return;
      if(token!=epoch||!active){
        await mic.stop();
        if(mounted&&token==epoch)setState(()=>phase=_Phase.ready);
        return;
      }
      audio.clear();
      setState(()=>phase=_Phase.recording);
      subscription=stream.listen((chunk){
        if(!mounted||token!=epoch||phase!=_Phase.recording)return;
        final left=limit-audio.length;
        audio.add(chunk.length>left?chunk.sublist(0,left):chunk);
        if(audio.length>=limit)finish();
      },onError:(_)=>finish(discard:true),onDone:()=>finish());
      timer=Timer.periodic(const Duration(seconds:1),(t){
        if(t.tick>=20){finish();return;}
        if(mounted)setState(()=>seconds=t.tick);
      });
    }catch(_){
      if(mounted&&token==epoch)setState((){phase=_Phase.ready;error='تعذّر تشغيل الميكروفون.';});
    }
  }
  Future<void> finish({bool discard=false})async{
    if(!mounted||phase!=_Phase.recording)return;
    final token=++epoch;
    timer?.cancel();
    setState(()=>phase=_Phase.decoding);
    final bytes=audio.takeBytes();
    try{
      // Detach immediately, even when the recorder only closes its stream on stop.
      unawaited(subscription?.cancel());
      subscription=null;
      await mic.stop();
      if(!mounted||token!=epoch)return;
      if(!active||discard||bytes.length<12800)throw const FormatException();
      final result=await widget.transcribe(path!,bytes);
      if(!mounted||!active||token!=epoch||ModalRoute.of(context)?.isCurrent!=true)return;
      if(result.trim().isEmpty)throw const FormatException();
      Navigator.pop(context,result.trim());
    }catch(e){
      if(mounted&&token==epoch)setState((){
        phase=_Phase.ready;
        error=discard?'أُلغي التسجيل.':e is FormatException?'لم ألتقط كلامًا واضحًا. حاول مجددًا.':'تعذّر تحويل الصوت على الجهاز.';
      });
    }finally{bytes.fillRange(0,bytes.length,0);}
  }
  @override Widget build(BuildContext context){
    final recording=phase==_Phase.recording;
    final progress=phase==_Phase.loading&&total!=null&&total!>0?(received/total!).clamp(0.0,1.0).toDouble():null;
    final theme=Theme.of(context);
    return Scaffold(appBar:AppBar(title:const Text('إملاء صوتي')),body:SafeArea(child:ListView(
      padding:const EdgeInsets.all(20),children:[
        Container(padding:const EdgeInsets.all(24),decoration:BoxDecoration(
          borderRadius:BorderRadius.circular(26),gradient:const LinearGradient(colors:[Color(0xff103e42),Color(0xff087665)])),
          child:Column(children:[
            Icon(recording?Icons.graphic_eq:Icons.mic_none_rounded,size:54,color:const Color(0xffacf4d9)),
            const SizedBox(height:12),
            Text(recording?'أتسمّع لك الآن':'تكلّم بالعربية',style:theme.textTheme.headlineSmall?.copyWith(color:Colors.white)),
            const SizedBox(height:8),
            const Text('يبقى الصوت على جهازك. راجع النص في المسودة قبل الإرسال.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white)),
          ])),
        const SizedBox(height:22),
        if(error!=null)Padding(padding:const EdgeInsets.only(bottom:14),child:Text(error!,style:TextStyle(color:theme.colorScheme.error))),
        if(phase==_Phase.unsupported)const Text('الإملاء المحلي غير متاح في هذه النسخة. يمكنك استخدام لوحة المفاتيح.'),
        if(phase==_Phase.missing||phase==_Phase.loading)...[
          Text('Whisper Tiny · 78 MB',style:theme.textTheme.titleMedium),
          const Text('تنزيل اختياري من Hugging Face لمرة واحدة. يعمل الإملاء بعده دون إنترنت.'),
          const SizedBox(height:12),
          if(received>0)Text('تم تنزيل ${(received/1000000).toStringAsFixed(1)} MB'),
          if(phase==_Phase.loading)...[
            LinearProgressIndicator(value:progress),
            TextButton(onPressed:model.cancel,child:const Text('إيقاف التنزيل')),
          ]else FilledButton.icon(onPressed:download,icon:const Icon(Icons.download),
            label:Text(received==0?'تنزيل النموذج':'استئناف التنزيل')),
        ],
        if(phase==_Phase.ready)...[
          const Text('جرّب قول «أشتي كيلوين سكر وعلبتين تونة». مدة التسجيل حتى 20 ثانية.'),
          const SizedBox(height:12),
          FilledButton.icon(onPressed:start,icon:const Icon(Icons.mic),label:const Text('بدء التسجيل')),
        ],
        if(recording)...[
          LinearProgressIndicator(value:seconds/20),
          Center(child:Text('$seconds / 20 ثانية')),
          FilledButton.icon(onPressed:()=>finish(),icon:const Icon(Icons.stop),label:const Text('تحويل إلى مسودة')),
          TextButton(onPressed:()=>finish(discard:true),child:const Text('إلغاء التسجيل')),
        ],
        if(const [_Phase.checking,_Phase.starting,_Phase.decoding].contains(phase))...[
          const LinearProgressIndicator(),
          Text(phase==_Phase.decoding?'جارٍ تحويل الصوت إلى نص…':'جارٍ التحضير…'),
        ],
      ])));
  }
}
