import 'package:flutter/services.dart' show MethodChannel, PlatformException, MissingPluginException, HapticFeedback;
import 'package:flutter/gestures.dart' show EagerGestureRecognizer;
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

/// Hold to dictate, slide up to lock, tap the locked button to finish.
/// Only the draft is changed. A send action always requires a separate tap.
class InlineDictation extends StatefulWidget {
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<bool> onActive;
  final ValueChanged<String>? onText;
  final Widget? idleIcon;
  final VoiceInput? voiceInput;
  const InlineDictation({super.key,required this.controller,required this.onActive,
    this.enabled=true,this.onText,this.idleIcon,this.voiceInput});
  @override State<InlineDictation> createState()=>_InlineDictationState();
}

class _InlineDictationState extends State<InlineDictation> with WidgetsBindingObserver {
  static const channel=MethodChannel('matjari/inline_speech');
  static int sequence=0;
  static _InlineDictationState? owner;
  final model=DictationModel();
  late final mic=widget.voiceInput??_Microphone();
  int id=0;
  int? pointer;
  double origin=0;
  bool running=false,locked=false,ending=false,aborted=false,downloading=false;
  bool native=false;
  String base='',partial='';
  Timer? cutoff;
  Completer<void>? released;
  int percent=0;

  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.paused||state==AppLifecycleState.hidden||
        state==AppLifecycleState.detached)finish(cancel:true);
  }
  @override void didUpdateWidget(InlineDictation old){
    super.didUpdateWidget(old);
    if(!widget.enabled&&running)finish(cancel:true);
  }
  @override void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    cutoff?.cancel();
    aborted=true;
    ending=true;
    if(native)signal('cancel');
    if(released!=null&&!released!.isCompleted)released!.complete();
    if(owner==this){owner=null;channel.setMethodCallHandler(null);}
    model.cancel();
    if(!running&&released!=null)mic.dispose();
    super.dispose();
  }
  bool get live=>mounted&&!aborted&&owner==this;
  void notice(String text,{bool offer=false}){
    if(!mounted)return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(SnackBar(
      content:Text(text),action:offer?SnackBarAction(label:'تنزيل 78 MB',onPressed:download):null));
  }
  Future<void> download()async{
    if(!mounted||running||downloading)return;
    setState((){downloading=true;percent=0;});
    try{
      await model.download((n,size){
        if(!mounted||size==null||size<=0)return;
        final p=n*100~/size;
        if(p!=percent)setState(()=>percent=p);
      });
      notice('الإملاء جاهز. اضغط باستمرار وتحدث.');
    }catch(_){notice('تعذر تنزيل نموذج الإملاء. أعد المحاولة.');}
    finally{if(mounted)setState(()=>downloading=false);}
  }
  Future<void> signal(String action)async{
    try{await channel.invokeMethod<void>(action,id);}catch(_){}
  }
  void finish({bool cancel=false}){
    if(!running)return;
    if(cancel)aborted=true;
    if(ending&&!cancel)return;
    ending=true;
    pointer=null;
    if(native){
      signal(cancel?'cancel':'stop');
      final n=id;
      cutoff?.cancel();
      cutoff=Timer(const Duration(seconds:4),(){
        if(live&&native&&ending&&id==n)signal('cancel');
      });
    }
    if(released!=null&&!released!.isCompleted)released!.complete();
    if(mounted&&!cancel)setState((){});
  }
  void write(String words,{bool commit=false}){
    if(!live)return;
    partial=words.trim();
    final value=[base.trimRight(),partial].where((s)=>s.isNotEmpty).join(' ');
    final clipped=value.characters.take(500).toString();
    widget.controller.value=TextEditingValue(text:clipped,selection:TextSelection.collapsed(offset:clipped.length));
    widget.onText?.call(clipped);
    if(commit){base=clipped;partial='';}
    if(clipped!=value)finish();
  }
  Future<void> device()async{
    channel.setMethodCallHandler((call)async{
      if(live&&native&&call.method=='partial/$id'&&call.arguments is String){
        final text=call.arguments as String;
        if(text.trim().isNotEmpty)write(text);
      }
    });
    while(live&&!ending){
      id=++sequence;
      native=true;
      try{
        final text=await channel.invokeMethod<String>('listen',id).timeout(const Duration(seconds:45));
        if(live&&((text??'').trim().isNotEmpty||partial.isNotEmpty)){
          write((text??'').trim().isEmpty?partial:text!,commit:true);
        }
      }on PlatformException catch(e){
        if(partial.isNotEmpty)write(partial,commit:true);
        if(e.code!='speech_6'&&e.code!='speech_7')rethrow;
      }on TimeoutException{
        await signal('cancel');
        if(partial.isNotEmpty)write(partial,commit:true);
      }finally{native=false;}
      if(!ending&&live)await Future<void>.delayed(const Duration(milliseconds:220));
    }
  }
  Future<void> offline()async{
    if(!live)return;
    final path=await model.installed();
    if(!live)return;
    if(path==null){
      notice('الإملاء العربي على الجهاز غير متاح. نزّل Whisper مرة واحدة.',offer:true);
      return;
    }
    if(ending)return;
    if(!canDictate()){notice('مكتبة الإملاء غير متاحة في هذه النسخة.');return;}
    final bytes=BytesBuilder();
    final input=await mic.start();

    final sub=input.listen((chunk){
      if(live&&bytes.length<640000)bytes.add(bytes.length+chunk.length<=640000?chunk:Uint8List.sublistView(chunk,0,640000-bytes.length));
      if(bytes.length>=640000)finish();
    },onError:(Object _){finish();},onDone:(){finish();});
    Future<void>? preview;
    int decoded=0;
    Future<void> update()async{
      final sample=bytes.toBytes();
      decoded=sample.length;
      try{
        final text=await transcribeArabic(path,sample);
        if(live&&text.isNotEmpty)write(text);
      }catch(_){decoded=0;}
    }
    final timer=Timer.periodic(const Duration(milliseconds:1400),(_){
      if(!ending&&live&&preview==null&&bytes.length-decoded>=12800){
        preview=update().whenComplete((){preview=null;});
      }
    });
    try{
      await released!.future;
    }finally{
      timer.cancel();
      try{await mic.stop();}finally{await sub.cancel();}
    }
    final pendingPreview=preview;
    if(pendingPreview!=null)await pendingPreview;
    if(live&&bytes.length>=12800&&bytes.length!=decoded)await update();
    if(live&&partial.isEmpty)notice('لم أسمع كلامًا واضحًا، حاول مرة أخرى.');
    bytes.clear();
  }
  Future<void> begin()async{
    if(!widget.enabled||running||downloading||owner!=null)return;
    owner=this;
    base=widget.controller.text;partial='';
    released=Completer<void>();
    setState((){running=true;locked=false;ending=false;aborted=false;});
    widget.onActive(true);
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    cutoff=Timer(const Duration(seconds:60),(){finish();});
    try{
      if(!await mic.permission()){notice('اسمح للميكروفون بالإملاء الصوتي.');return;}
      if(!live||ending)return;
      try{await device();}
      on PlatformException{await offline();}
      on MissingPluginException{await offline();}
    }catch(_){if(live)notice('تعذر تشغيل الإملاء. تحقق من إذن الميكروفون.');}
    finally{
      cutoff?.cancel();
      if(owner==this){owner=null;channel.setMethodCallHandler(null);}
      if(mounted){
        setState((){running=false;pointer=null;locked=false;ending=false;});
        widget.onActive(false);
      }else{await mic.dispose();}
    }
  }
  void down(PointerDownEvent e){
    if(locked){finish();return;}
    if(running||!widget.enabled||downloading||owner!=null)return;
    pointer=e.pointer;origin=e.position.dy;
    begin();
  }
  @override Widget build(BuildContext context){
    final label=downloading?'تنزيل الإملاء $percent٪':ending?'تحويل الصوت إلى نص':
      locked?'إيقاف الإملاء':running?'اسحب للأعلى للتثبيت':'اضغط مطولًا للإملاء واسحب للأعلى للتثبيت';
    return Semantics(button:true,label:label,onTap:!widget.enabled||downloading?null:(){
      if(running){finish();}else{begin();if(running)setState(()=>locked=true);}
    },child:RawGestureDetector(gestures:{
        EagerGestureRecognizer:GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          ()=>EagerGestureRecognizer(),(g){}),
      },child:Listener(behavior:HitTestBehavior.opaque,onPointerDown:down,
      onPointerMove:(e){
        if(e.pointer==pointer&&running&&!locked&&!ending&&origin-e.position.dy>=48){
          setState(()=>locked=true);HapticFeedback.mediumImpact();
        }
      },
      onPointerUp:(e){if(e.pointer==pointer&&!locked)finish();},
      onPointerCancel:(e){if(e.pointer==pointer&&!locked)finish();},
      child:AnimatedContainer(duration:const Duration(milliseconds:150),
        width:48,height:48,alignment:Alignment.center,
        decoration:BoxDecoration(shape:BoxShape.circle,color:running?Colors.red.shade700:Colors.transparent),
        child:downloading?Text('$percent%'):ending?const SizedBox.square(dimension:19,
          child:CircularProgressIndicator(strokeWidth:2,color:Colors.white)):
          !running&&widget.idleIcon!=null?widget.idleIcon:Icon(locked?Icons.stop_rounded:running?Icons.keyboard_double_arrow_up:Icons.mic_none_rounded,
            color:running?Colors.white:widget.enabled?null:Colors.grey)))));
  }
}
