import 'dart:async';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

class DictationModel {
  static final source=Uri.parse('https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.bin');
  static const digest='be07e048e1e599ad46341c8d2a135645097a538221678b7acdd1b1919c6e1b21';
  static const maxBytes=80*1024*1024;
  final Future<Directory> Function() directory;
  final Uri url;
  final String expected;
  HttpClient? _client;
  bool _cancelled=false;
  DictationModel({this.directory=getApplicationSupportDirectory,Uri? uri,this.expected=digest}):url=uri??source;

  Future<File> _file([String suffix=''])async=>File('${(await directory()).path}/ggml-tiny.bin$suffix');
  Future<bool> _valid(File file)async=>await file.length()<=maxBytes&&
      (await sha256.bind(file.openRead()).first).toString()==expected;

  Future<String?> installed()async{
    final file=await _file();
    if(!await file.exists())return null;
    if(await _valid(file))return file.path;
    await file.delete();
    return null;
  }
  Future<int> partial()async{
    final file=await _file('.part');
    return await file.exists()?await file.length():0;
  }
  void cancel(){
    _cancelled=true;
    _client?.close(force:true);
  }
  Future<void> remove()async{
    for(final suffix in ['', '.part']){
      final file=await _file(suffix);
      if(await file.exists())await file.delete();
    }
  }

  Future<String> download(void Function(int,int?) progress)async{
    if(_client!=null)throw StateError('Already downloading');
    _cancelled=false;
    final client=HttpClient()..connectionTimeout=const Duration(seconds:20)..autoUncompress=false;
    _client=client;
    try{
      final file=await _file('.part');
      var offset=await partial();
      if(offset>0&&await _valid(file))return (await file.rename((await _file()).path)).path;
      if(offset>=maxBytes){await file.delete();offset=0;}
      final request=await client.getUrl(url);
      request.headers.set(HttpHeaders.acceptEncodingHeader,'identity');
      if(offset>0)request.headers.set(HttpHeaders.rangeHeader,'bytes=$offset-');
      final response=await request.close().timeout(const Duration(seconds:30));
      if(response.statusCode==200){
        offset=0;
      }else if(response.statusCode==206){
        final range=response.headers.value(HttpHeaders.contentRangeHeader)??'';
        if(!range.startsWith('bytes $offset-'))throw const FormatException();
      }else{
        if(response.statusCode==416&&await file.exists())await file.delete();
        throw HttpException('Download failed');
      }
      final total=response.contentLength<0?null:offset+response.contentLength;
      if(total!=null&&total>maxBytes)throw const FormatException();
      final sink=await file.open(mode:offset==0?FileMode.write:FileMode.append);
      var received=offset;
      try{
        await for(final chunk in response.timeout(const Duration(seconds:35))){
          if(_cancelled)throw const HttpException('Cancelled');
          received+=chunk.length;
          if(received>maxBytes)throw const FormatException();
          await sink.writeFrom(chunk);
          progress(received,total);
        }
      }finally{await sink.close();}
      if(_cancelled||total!=null&&received!=total)throw const HttpException('Incomplete');
      if(!await _valid(file)){
        await file.delete();
        throw const FormatException();
      }
      return (await file.rename((await _file()).path)).path;
    }finally{client.close(force:true);_client=null;}
  }
}
