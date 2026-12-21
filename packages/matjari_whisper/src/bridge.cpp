#include "whisper.h"
#include <cstdint>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

// In-memory PCM16 mono, 16 kHz. Avoid simultaneous model allocations on low-RAM phones.
extern "C" __attribute__((visibility("default")))
int32_t matjari_transcribe(const char *model, const int16_t *pcm, int32_t count,
                           char *text, int32_t capacity) noexcept {
    if (!model || !pcm || !text || capacity < 2 || count < 6400 || count > 320000) return -1;
    try {
        static std::mutex gate;
        std::unique_lock<std::mutex> lock(gate, std::try_to_lock);
        if (!lock) return -2;
        std::vector<float> samples(count);
        int voiced = 0;
        for (int i = 0; i < count; ++i) {
            samples[i] = pcm[i] / 32768.0f;
            if (pcm[i] > 220 || pcm[i] < -220) ++voiced;
        }
        if (voiced < 400) return 0;
        auto cfg = whisper_context_default_params();
        cfg.use_gpu = false;
        std::unique_ptr<whisper_context, decltype(&whisper_free)> ctx(
            whisper_init_from_file_with_params(model, cfg), whisper_free);
        if (!ctx || !whisper_is_multilingual(ctx.get())) return -3;
        auto p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
        p.language = "ar";
        p.translate = false;
        p.n_threads = 2;
        p.no_context = p.no_timestamps = true;
        p.print_realtime = p.print_progress = p.print_timestamps = p.print_special = false;
        p.suppress_nst = true;
        p.temperature_inc = 0.0f;
        if (whisper_full(ctx.get(), p, samples.data(), count) != 0) return -4;
        std::string result;
        for (int i = 0; i < whisper_full_n_segments(ctx.get()); ++i) {
            if (whisper_full_get_segment_no_speech_prob(ctx.get(), i) > 0.65f) continue;
            result += whisper_full_get_segment_text(ctx.get(), i);
        }
        if (result.size() >= static_cast<size_t>(capacity)) return -5;
        std::memcpy(text, result.c_str(), result.size() + 1);
        return static_cast<int32_t>(result.size());
    } catch (...) { return -6; }
}
