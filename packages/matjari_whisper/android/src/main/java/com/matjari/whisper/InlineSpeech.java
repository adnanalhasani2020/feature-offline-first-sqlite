package com.matjari.whisper;

import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import java.util.ArrayList;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/** One on-device utterance at a time. Never fall back to a network recognizer. */
public final class InlineSpeech implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private Context context;
    private MethodChannel channel;
    private SpeechRecognizer current;
    private MethodChannel.Result pending;
    private int session;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "matjari/inline_speech");
        channel.setMethodCallHandler(this);
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        finish(null, 0);
        channel.setMethodCallHandler(null);
        channel = null;
        context = null;
    }

    private void finish(String text, int error) {
        SpeechRecognizer old = current;
        MethodChannel.Result result = pending;
        current = null;
        pending = null;
        if (old != null) old.destroy();
        if (result == null) return;
        if (error == 0) result.success(text);
        else result.error("speech_" + error, "Device recognition unavailable", null);
    }

    private static String best(Bundle data) {
        ArrayList<String> lines = data == null ? null :
            data.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
        return lines == null || lines.isEmpty() ? "" : lines.get(0);
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        int id = (Integer) call.arguments;
        if (!"listen".equals(call.method)) {
            if (id == session && current != null) {
                if ("stop".equals(call.method)) {
                    try { current.stopListening(); }
                    catch (RuntimeException e) { finish(null, 5); }
                } else if ("cancel".equals(call.method)) finish(null, 0);
            }
            result.success(null);
            return;
        }
        finish(null, 0);
        pending = result;
        session = id;
        try {
            if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) {
                finish(null, 12);
                return;
            }
            final SpeechRecognizer engine = SpeechRecognizer.createOnDeviceSpeechRecognizer(context);
            current = engine;
            engine.setRecognitionListener(new RecognitionListener() {
                public void onReadyForSpeech(Bundle data) {}
                public void onBeginningOfSpeech() {}
                public void onRmsChanged(float rms) {}
                public void onBufferReceived(byte[] buffer) {}
                public void onEndOfSpeech() {}
                public void onEvent(int type, Bundle data) {}
                public void onError(int error) {
                    if (engine == current) finish(null, error);
                }
                public void onPartialResults(Bundle data) {
                    if (engine == current) channel.invokeMethod("partial/" + session, best(data));
                }
                public void onResults(Bundle data) {
                    if (engine == current) finish(best(data), 0);
                }
            });
            Intent intent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA");
            intent.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
            intent.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
            engine.startListening(intent);
        } catch (RuntimeException e) {
            finish(null, 5);
        }
    }
}
