import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'odoo_discuss.dart';

bool canPreviewImage(String mime) =>
    const {'image/jpeg', 'image/png', 'image/webp'}.contains(mime.toLowerCase());
bool canPlayAudio(String mime) =>
    const {'audio/mpeg', 'audio/mp4', 'audio/aac', 'audio/ogg', 'audio/wav',
      'audio/x-wav', 'audio/webm', 'audio/x-m4a'}.contains(mime.toLowerCase());

class VoiceDraft {
  final Uint8List bytes;
  const VoiceDraft(this.bytes);
}

class VoiceRecorderPage extends StatefulWidget {
  const VoiceRecorderPage({super.key});
  @override
  State<VoiceRecorderPage> createState() => _VoiceRecorderPageState();
}
class _VoiceRecorderPageState extends State<VoiceRecorderPage> with WidgetsBindingObserver {
  AudioRecorder? recorder;
  Directory? folder;
  Timer? timer;
  Uint8List? draft;
  bool busy = false, recording = false, foreground = true;
  int elapsed = 0;
  String? error;
  @override
  void initState() {super.initState(); WidgetsBinding.instance.addObserver(this);}
  Future<void> start() async {
    if (busy || recording || !foreground) return;
    setState(() {busy = true; error = null; draft = null; elapsed = 0;});
    try {
      final current = recorder ??= AudioRecorder();
      if (!await current.hasPermission()) throw const ChatFailure('يلزم السماح بالميكروفون.');
      if (!mounted || !foreground) return;
      final root = await getTemporaryDirectory();
      folder ??= await root.createTemp('matjari_voice_');
      if (!mounted || !foreground) return;
      await current.start(const RecordConfig(encoder: AudioEncoder.aacLc,
        bitRate: 64000, sampleRate: 24000, numChannels: 1),
        path: folder!.path + '/voice.m4a');
      if (!mounted || !foreground) {await current.stop(); return;}
      setState(() => recording = true);
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => elapsed++);
        if (elapsed >= 120) unawaited(finish());
      });
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر بدء التسجيل.');
    } finally {if (mounted) setState(() => busy = false);}
  }
  Future<void> finish({bool discard = false}) async {
    if (busy || !recording) return;
    timer?.cancel();
    setState(() {busy = true; recording = false;});
    try {
      final path = await recorder!.stop();
      if (path != null) {
        final file = File(path);
        try {
          if (!discard && foreground) {
            final bytes = await boundedFile(file.openRead());
            if (bytes.isEmpty) throw const ChatFailure('التسجيل فارغ.');
            if (mounted && foreground) setState(() => draft = bytes);
          }
        } finally {if (await file.exists()) await file.delete();}
      }
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر إنهاء التسجيل أو قراءة الملف.');
    } finally {if (mounted) setState(() => busy = false);}
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground && recording) unawaited(finish(discard: true));
  }
  Future<void> cleanup() async {
    try {await recorder?.dispose();} catch (_) {}
    try {await folder?.delete(recursive: true);} catch (_) {}
  }
  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    unawaited(cleanup());
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => PopScope(canPop: !busy && !recording, child: Scaffold(
    appBar: AppBar(title: const Text('رسالة صوتية')),
    body: SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(recording ? Icons.mic : Icons.mic_none, size: 64,
          color: recording ? Theme.of(context).colorScheme.error : null),
        Text((elapsed ~/ 60).toString() + ':' + (elapsed % 60).toString().padLeft(2, '0') + ' / 2:00'),
        const Text('لا يُرسل التسجيل قبل اختيارك.'),
        if (busy) const CircularProgressIndicator(),
        if (error != null) Text(error!),
        if (draft != null) ...[
          const Text('التسجيل جاهز'),
          AudioControls(bytes: draft!, mime: 'audio/mp4'),
          FilledButton(onPressed: busy ? null : () => Navigator.of(context).pop(VoiceDraft(draft!)),
            child: const Text('استخدام التسجيل')),
        ],
        FilledButton.tonal(onPressed: busy ? null : recording ? () => finish() : start,
          child: Text(recording ? 'إيقاف التسجيل' : draft == null ? 'بدء التسجيل' : 'إعادة التسجيل')),
        if (recording) TextButton(onPressed: busy ? null : () => finish(discard: true), child: const Text('إلغاء التسجيل')),
      ]))))));
}

class AudioControls extends StatefulWidget {
  final Uint8List bytes;
  final String mime;
  const AudioControls({super.key, required this.bytes, required this.mime});
  @override
  State<AudioControls> createState() => _AudioControlsState();
}
class _AudioControlsState extends State<AudioControls> with WidgetsBindingObserver {
  AudioPlayer? player;
  StreamSubscription<void>? completion;
  bool busy = false, playing = false, foreground = true;
  String? error;
  @override
  void initState() {super.initState(); WidgetsBinding.instance.addObserver(this);}
  Future<void> toggle() async {
    if (busy || !foreground) return;
    setState(() {busy = true; error = null;});
    try {
      if (playing) {
        await player?.stop();
        if (mounted) setState(() => playing = false);
      } else {
        final current = player ??= AudioPlayer();
        completion ??= current.onPlayerComplete.listen((_) {
          if (mounted) setState(() => playing = false);
        });
        await current.play(BytesSource(widget.bytes, mimeType: widget.mime));
        if (!foreground || !mounted) {await current.stop(); return;}
        setState(() => playing = true);
      }
    } catch (_) {
      if (mounted) setState(() {playing = false; error = 'تعذر تشغيل هذا الصوت.';});
    } finally {if (mounted) setState(() => busy = false);}
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground && player != null) {
      unawaited(player!.stop().catchError((Object _) {}));
      if (mounted) setState(() => playing = false);
    }
  }
  @override
  void didUpdateWidget(covariant AudioControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bytes, widget.bytes)) {
      final old = player;
      player = null;
      unawaited(completion?.cancel());
      completion = null;
      if (old != null) unawaited(old.dispose());
      playing = false;
    }
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(completion?.cancel());
    unawaited(player?.dispose());
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    FilledButton.tonalIcon(onPressed: busy ? null : toggle,
      icon: Icon(playing ? Icons.stop : Icons.play_arrow),
      label: Text(playing ? 'إيقاف الصوت' : 'تشغيل الصوت')),
    if (error != null) Text(error!),
  ]);
}

class MediaPreviewPage extends StatefulWidget {
  final DiscussService service;
  final int channel;
  final ChatAttachment file;
  const MediaPreviewPage({super.key, required this.service, required this.channel, required this.file});
  @override
  State<MediaPreviewPage> createState() => _MediaPreviewPageState();
}
class _MediaPreviewPageState extends State<MediaPreviewPage> {
  Uint8List? bytes;
  bool busy = true;
  String? error;
  @override
  void initState() {super.initState(); load();}
  Future<void> load() async {
    try {
      final result = await widget.service.downloadFile(widget.channel, widget.file);
      if (mounted) setState(() => bytes = result);
    } catch (e) {
      if (mounted) setState(() => error = e is ChatFailure ? e.message : 'تعذر تحميل الوسائط.');
    } finally {if (mounted) setState(() => busy = false);}
  }
  @override
  void dispose() {
    if (bytes != null && canPreviewImage(widget.file.mime)) {
      unawaited(ResizeImage.resizeIfNeeded(1600, 1600, MemoryImage(bytes!)).evict());
    }
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.file.name)),
    body: SafeArea(child: Center(child: busy ? const CircularProgressIndicator()
      : error != null ? Text(error!)
      : bytes == null ? const Text('لا توجد بيانات')
      : canPreviewImage(widget.file.mime)
        ? InteractiveViewer(maxScale: 4, child: Image.memory(bytes!, cacheWidth: 1600, cacheHeight: 1600,
            fit: BoxFit.contain, errorBuilder: (_, __, ___) => const Text('تعذر عرض الصورة.')))
        : canPlayAudio(widget.file.mime)
          ? AudioControls(bytes: bytes!, mime: widget.file.mime)
          : const Text('هذا النوع غير مدعوم للمعاينة.'))));
}
