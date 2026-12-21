import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'assistant_intents.dart';

typedef HistoryLine = ({bool question, String text});

/// Text snapshots only. No model calls, executable actions, or account choices.
class SavedChat {
  final int id;
  final String title;
  final List<HistoryLine> lines;
  final List<String> steps;
  final bool pinned;
  const SavedChat(this.id,this.title,this.lines,{this.steps=const [],this.pinned=false});
  SavedChat togglePin()=>SavedChat(id,title,lines,steps:steps,pinned:!pinned);
  bool matches(String query)=>simplifyArabic(title).contains(query)||
      lines.any((line)=>simplifyArabic(line.text).contains(query));
  Map<String,dynamic> encode()=>{'id':id,'title':title,'pinned':pinned,'steps':steps,
    'lines':[for(final line in lines)[line.question,line.text]]};

  factory SavedChat.decode(dynamic value){
    if(value is! Map)throw const FormatException();
    final id=value['id'],title=value['title'],pin=value['pinned'],steps=value['steps'],lines=value['lines'];
    if(id is! int||id<=0||id>8640000000000000||title is! String||title.trim().isEmpty||
        title.length>160||pin is! bool||steps is! List||steps.length>4||
        steps.toSet().length!=steps.length||steps.any((v)=>v is! String||v.length>40)||
        lines is! List||lines.isEmpty||lines.length>160)throw const FormatException();
    final messages=<HistoryLine>[];
    for(final line in lines){
      if(line is! List||line.length!=2||line[0] is! bool||line[1] is! String||
          line[1].isEmpty||line[1].length>(line[0]?500:1000))throw const FormatException();
      messages.add((question:line[0] as bool,text:line[1] as String));
    }
    return SavedChat(id,title,messages,pinned:pin,steps:List<String>.from(steps));
  }
}

class AssistantHistory {
  static const _storage=FlutterSecureStorage(aOptions:AndroidOptions(resetOnError:false));
  static const limit=20;
  static const _maxBytes=128*1024;
  final String key;
  final bool Function() active;
  final Future<String?> Function() read;
  final Future<void> Function(String?) write;
  AssistantHistory(this.key,this.active,this.read,this.write);

  static String scope(String origin,String db,int uid,int partner)=>
    'matjari.assistant.v1.${base64Url.encode(utf8.encode(jsonEncode([origin,db,uid,partner])))}';

  factory AssistantHistory.device(String key,bool Function() active)=>AssistantHistory(key,active,
    ()=>_storage.read(key:key),
    (value)=>value==null?_storage.delete(key:key):_storage.write(key:key,value:value));

  void check(){
    if(!active())throw StateError('Session changed');
  }
  static List<SavedChat> decode(String? data){
    if(data==null)return [];
    if(utf8.encode(data).length>_maxBytes)throw const FormatException();
    final items=jsonDecode(data);
    if(items is! List||items.length>limit)throw const FormatException();
    final chats=items.map(SavedChat.decode).toList();
    if(chats.map((c)=>c.id).toSet().length!=chats.length)throw const FormatException();
    return chats;
  }
  Future<List<SavedChat>> load()async{
    check();
    final value=await read();
    check();
    return decode(value);
  }

  // Serialize changes across reopened pages and always edit the latest version.
  static Future<void> _pending=Future.value();
  Future<List<SavedChat>> change(void Function(List<SavedChat>) edit){
    final task=_pending.then((_)async{
      final chats=await load();
      edit(chats);
      final raw=jsonEncode([for(final chat in chats)chat.encode()]);
      if(chats.length>limit||utf8.encode(raw).length>_maxBytes||chats.any((c)=>c.lines.length>160)){
        throw const HistoryFull();
      }
      final validated=decode(raw);
      check();
      await write(chats.isEmpty?null:raw);
      check();
      return validated;
    });
    _pending=task.then<void>((_) {},onError:(Object _) {});
    return task;
  }
}
class HistoryFull implements Exception {
  const HistoryFull();
}
