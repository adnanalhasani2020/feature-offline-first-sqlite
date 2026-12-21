import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:ffi/ffi.dart';

typedef _Native = Int32 Function(Pointer<Utf8>,Pointer<Int16>,Int32,Pointer<Utf8>,Int32);
typedef _Call = int Function(Pointer<Utf8>,Pointer<Int16>,int,Pointer<Utf8>,int);

_Call _open()=>DynamicLibrary.open('libmatjari_whisper.so')
    .lookupFunction<_Native,_Call>('matjari_transcribe');

bool canDictate(){
  try{_open();return true;}catch(_){return false;}
}

Future<String> transcribeArabic(String model,Uint8List pcm) => Isolate.run((){
  if(pcm.length.isOdd||pcm.length<12800||pcm.length>640000)throw const FormatException();
  final call=_open();
  return using((arena){
    final path=model.toNativeUtf8(allocator:arena);
    final audio=arena<Uint8>(pcm.length)..asTypedList(pcm.length).setAll(0,pcm);
    final output=arena<Uint8>(4096).cast<Utf8>();
    final size=call(path,audio.cast<Int16>(),pcm.length~/2,output,4096);
    if(size<0)throw StateError('Local transcription failed');
    return output.toDartString(length:size).trim();
  });
});
