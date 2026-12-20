import 'package:html/parser.dart' as html;
import '../chat/odoo_discuss.dart' show ChatFailure;
import 'phone_signup.dart' show internationalNumber, latinDigits;

typedef IdentityRequest = Future<String> Function(String path, Map<String,String>? form);
enum IdentityStep { ready, code, confirm }

/// The existing authenticated Odoo phone portal remains authoritative.
/// Only the known forms are understood and no raw HTML is displayed.
class IdentitySnapshot {
  final String? phone, account, destination, warning;
  final IdentityStep step;
  final Map<String,String> tokens;
  final List<String> history;
  const IdentitySnapshot._(this.phone,this.account,this.destination,this.warning,this.step,this.tokens,this.history);
  bool get verified => phone != null;

  factory IdentitySnapshot.parse(String source, int uid) {
    Never bad() => throw const ChatFailure('تعذّر التحقق من صفحة الهوية. تأكد من الجلسة وإضافة هوية الجوال.');
    final doc = html.parse(source);
    final section = doc.querySelector('section[dir="rtl"]');
    if(section == null) bad();
    final account = 'M-${uid.toString().padLeft(8,'0')}';
    String? phone;
    for(final p in section.querySelectorAll('p')) {
      final values=p.querySelectorAll('strong');
      if(values.length!=2)continue;
      if(values.first.text.trim()!=account) bad();
      phone=internationalNumber(values.last.text.trim());
    }
    final start=section.querySelector('form[action="/platform/start"]');
    final check=section.querySelector('form[action="/platform/check"]');
    final finish=section.querySelector('form[action="/platform/finish"]');
    if(check!=null&&finish!=null)bad();
    // Anonymous enrollment may never be mistaken for a signed-in flow.
    if(phone==null && (finish!=null
        ? finish.querySelector('input[name="confirm"]')!=null ||
          finish.querySelector('input[name="password"]')!=null
        : start?.querySelector('input[name="password"]')==null)) bad();
    final step=finish!=null?IdentityStep.confirm:check!=null?IdentityStep.code:IdentityStep.ready;
    String? destination;
    if(step==IdentityStep.code) {
      final value=check!.querySelector('label[for="otp"] b')?.text.trim();
      if(value==null)bad();
      destination=internationalNumber(value);
    }
    final tokens=<String,String>{};
    for(final entry in {'/platform/start':start,'/platform/check':check,'/platform/finish':finish}.entries) {
      if(entry.value==null)continue;
      final token=entry.value!.querySelector('input[name="csrf_token"]')?.attributes['value'];
      if(token==null||token.isEmpty||token.length>2048)bad();
      tokens[entry.key]=token;
    }
    if(step==IdentityStep.ready&&start==null&&phone==null)bad();
    final warning=section.querySelector('.alert-warning')?.text.trim();
    final history=section.querySelectorAll('details li').map((e)=>e.text.replaceAll(RegExp(r'\s+'),' ').trim())
      .where((e)=>e.isNotEmpty&&e.length<=256).take(50).toList(growable:false);
    return IdentitySnapshot._(phone,phone!=null?account:null,destination,
      warning==null||warning.isEmpty?null:warning.length<=220?warning:'لم يقبل أودو الطلب.',
      step,Map.unmodifiable(tokens),List.unmodifiable(history));
  }
}

class PhoneIdentityFlow {
  final int uid;
  final IdentityRequest request;
  IdentitySnapshot? snapshot;
  String? _target;
  bool _busy=false;
  PhoneIdentityFlow(this.uid,this.request);
  bool get canConfirm => snapshot?.step==IdentityStep.confirm && _target!=null;
  String? get target => _target;
  Future<void> _run(Future<void> Function() work)async{
    if(_busy)throw const ChatFailure('انتظر اكتمال الطلب الحالي.');
    _busy=true;
    try{await work();}finally{_busy=false;}
  }
  Future<void> refresh()=>_run(()async{
    snapshot=IdentitySnapshot.parse(await request('/platform',null),uid);
    final current=snapshot!;
    if(current.step==IdentityStep.code && current.destination!=current.phone) {
      _target=current.destination;
    } else if(current.step==IdentityStep.ready){_target=null;}
  });
  Future<void> _post(String path,Map<String,String> values)async{
    final before=snapshot;
    final token=before?.tokens[path];
    if(token==null)throw const ChatFailure('حدّث صفحة الهوية قبل المتابعة.');
    // Discard stale CSRF and status before any possible mutation.
    snapshot=null;
    final result=IdentitySnapshot.parse(await request(path,{...values,'csrf_token':token}),uid);
    snapshot=result;
    if(result.warning!=null)throw ChatFailure(result.warning!);
  }
  Future<void> send(String number,String channel,String password)=>_run(()async{
    final before=snapshot;
    if(before==null || before.step==IdentityStep.confirm || !const ['sms','whatsapp'].contains(channel)) {
      throw const ChatFailure('حدّث صفحة الهوية قبل طلب الرمز.');
    }
    final target=internationalNumber(number);
    if(before.phone==target)throw const ChatFailure('هذا رقمك الموثق الحالي.');
    if(!before.verified&&(password.isEmpty||password.length>256)) {
      throw const ChatFailure('أدخل كلمة مرور حسابك الحالي.');
    }
    _target=target;
    await _post('/platform/start',{'number':target,'channel':channel,
      if(!before.verified)'password':password});
    final current=snapshot!;
    if(current.step!=IdentityStep.code || current.destination!=(before.phone??target)) {
      snapshot=null;
      throw const ChatFailure('لم يتأكد إرسال الرمز للرقم المتوقع. حدّث الصفحة.');
    }
  });
  Future<void> verify(String input)=>_run(()async{
    final before=snapshot;
    final code=latinDigits(input.trim());
    if(before?.step!=IdentityStep.code||!RegExp(r'^[0-9]{4,10}$').hasMatch(code)) {
      throw const ChatFailure('أدخل رمز التحقق الصحيح.');
    }
    if(before!.destination!=before.phone) _target=before.destination;
    await _post('/platform/check',{'code':code});
    final current=snapshot!;
    if(current.step==IdentityStep.code&&current.destination!=current.phone&&before.destination==before.phone) {
      if(_target!=null&&_target!=current.destination) {
        snapshot=null;
        throw const ChatFailure('تغيّر الرقم المستهدف. حدّث الصفحة.');
      }
      _target=current.destination;
      return;
    }
    if(current.step!=IdentityStep.confirm)throw const ChatFailure('لم ينتقل التحقق إلى مرحلة الاعتماد.');
  });
  Future<void> finish()=>_run(()async{
    if(!canConfirm)throw const ChatFailure('لا يمكن تأكيد الرقم دون معرفة الرقم الذي تم التحقق منه.');
    final target=_target;
    await _post('/platform/finish',{});
    final current=snapshot!;
    if(current.phone!=target || current.step!=IdentityStep.ready || !current.verified) {
      snapshot=null;
      throw const ChatFailure('لم يتأكد حفظ الهوية. حدّث الصفحة قبل إعادة المحاولة.');
    }
    _target=null;
  });
}
