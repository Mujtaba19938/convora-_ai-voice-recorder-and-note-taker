#include "offline_speech.h"

#include <dlfcn.h>
#include <sys/stat.h>

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <iterator>
#include <mutex>
#include <set>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

#include "ggml-backend.h"
#include "whisper.h"

#ifdef __ANDROID__
#include <android/log.h>
#endif

// Silero's speech detector, built into this library (see CMakeLists.txt).
asm(".pushsection .rodata\n"
    ".hidden os_vad_start\n.global os_vad_start\n"
    ".hidden os_vad_end\n.global os_vad_end\n"
    ".balign 16\n"
    "os_vad_start: .incbin \"" OS_VAD_FILE "\"\n"
    "os_vad_end:\n"
    ".popsection\n");
extern "C" __attribute__((visibility("hidden"))) const uint8_t os_vad_start[];
extern "C" __attribute__((visibility("hidden"))) const uint8_t os_vad_end[];

namespace {

constexpr int kRate = 16000;
// Pieces of this length are read and transcribed one after the other, so an
// hour of sound never sits in memory at once.
constexpr int64_t kPiece = 180 * kRate;
// A piece ends at the quietest moment in its last stretch, not mid-word.
constexpr int64_t kSeam = 15 * kRate;
// Whisper hears 30 seconds at a time. Given more, it picks where to go on by
// itself, and at times skips a sentence or writes one twice. 20 did best in
// our tests.
constexpr int64_t kView = 20 * kRate;

void log_line(const std::string & line) {
#ifdef __ANDROID__
  __android_log_write(ANDROID_LOG_INFO, "offline_speech", line.c_str());
#else
  std::fprintf(stderr, "%s\n", line.c_str());
#endif
}

void quiet_log(ggml_log_level level, const char * text, void *) {
  if (level == GGML_LOG_LEVEL_ERROR) log_line(text);
}

// The library built for this phone's processor, or "" when none loads.
std::string load_cpu(const std::string & dir) {
#if defined(__ANDROID__)
  static const char * const names[] = {
      "android_armv9.2_2", "android_armv9.2_1", "android_armv9.0_1",
      "android_armv8.6_1", "android_armv8.2_2", "android_armv8.2_1",
      "android_armv8.0_1"};
#else
  static const char * const names[] = {
      "sapphirerapids", "zen4", "cooperlake", "icelake", "cascadelake",
      "skylakex", "alderlake", "haswell", "sandybridge", "sse42", "x64"};
#endif
  static std::mutex lock;
  static std::string loaded;
  std::lock_guard<std::mutex> hold(lock);
  if (!loaded.empty()) return loaded;
  std::string best;
  int best_score = 0;
  for (const char * name : names) {
    const std::string file =
        (dir.empty() ? "" : dir + "/") + "libggml-cpu-" + name + ".so";
    void * lib = dlopen(file.c_str(), RTLD_NOW | RTLD_LOCAL);
    if (lib == nullptr) continue;
    const auto score =
        reinterpret_cast<int (*)()>(dlsym(lib, "ggml_backend_score"));
    const int s = score == nullptr ? 0 : score();
    if (s > best_score) {
      best_score = s;
      best = file;
    }
    dlclose(lib);
  }
  if (best.empty() || ggml_backend_load(best.c_str()) == nullptr) return "";
  loaded = best;
  return loaded;
}

// The big cores: the small ones hold the others up.
int thread_count() {
  const int cores = std::max(1u, std::thread::hardware_concurrency());
  std::vector<long> speeds;
  for (int i = 0; i < cores; i++) {
    const std::string path = "/sys/devices/system/cpu/cpu" + std::to_string(i) +
                             "/cpufreq/cpuinfo_max_freq";
    if (FILE * f = std::fopen(path.c_str(), "r")) {
      long khz = 0;
      if (std::fscanf(f, "%ld", &khz) == 1) speeds.push_back(khz);
      std::fclose(f);
    }
  }
  int fast = 0;
  if (!speeds.empty()) {
    const long slowest = *std::min_element(speeds.begin(), speeds.end());
    fast = static_cast<int>(std::count_if(
        speeds.begin(), speeds.end(), [&](long s) { return s > slowest; }));
  }
  return std::min(cores, std::clamp(fast, 4, 6));
}

struct Segment {
  int64_t start_ms;
  int64_t end_ms;
  std::string text;
};

struct Heard {
  std::vector<Segment> segments;
  // How sure Whisper was, weighted by length; 0 is certain.
  double sure = 0;
  bool any = false;
};

std::string escaped(const std::string & text) {
  std::string out;
  for (const char c : text) {
    const auto u = static_cast<unsigned char>(c);
    if (c == '"' || c == '\\') {
      out += '\\';
      out += c;
    } else if (u < 0x20) {
      char hex[8];
      std::snprintf(hex, sizeof hex, "\\u%04x", u);
      out += hex;
    } else {
      out += c;
    }
  }
  return out;
}

// The same words over and over, which Whisper is wrongly sure of.
bool looping(const Heard & heard) {
  std::set<std::string> different;
  int words = 0;
  for (const auto & s : heard.segments) {
    std::istringstream in(s.text);
    for (std::string w; in >> w; words++) different.insert(w);
  }
  return words >= 12 && different.size() * 4 < static_cast<size_t>(words);
}

double loudness(const float * samples, int64_t count) {
  double sum = 0;
  for (int64_t i = 0; i < count; i++) sum += samples[i] * samples[i];
  return count == 0 ? 0 : std::sqrt(sum / static_cast<double>(count));
}

// Where in [from, to) it's quietest, looking at 0.2 s at a time.
int64_t quietest(const std::vector<float> & samples, int64_t from, int64_t to) {
  constexpr int64_t window = kRate / 5;
  int64_t at = to;
  double least = INFINITY;
  for (int64_t i = from; i + window <= to; i += window / 2) {
    const double rms = loudness(&samples[i], window);
    if (rms < least) {
      least = rms;
      at = i + window / 2;
    }
  }
  return at;
}

// A stretch with talking: where it lies in the piece, and where it went in the
// sound given to Whisper. In samples.
struct Talk {
  int64_t from;
  int64_t to;
  int64_t at;
};

whisper_vad_context * load_vad(int threads) {
  size_t at = 0;
  whisper_model_loader loader = {};
  loader.context = &at;
  loader.read = [](void * context, void * out, size_t size) {
    auto & pos = *static_cast<size_t *>(context);
    const size_t left = static_cast<size_t>(os_vad_end - os_vad_start) - pos;
    const size_t count = std::min(size, left);
    std::memcpy(out, os_vad_start + pos, count);
    pos += count;
    return count;
  };
  loader.eof = [](void * context) {
    return *static_cast<size_t *>(context) >=
           static_cast<size_t>(os_vad_end - os_vad_start);
  };
  loader.close = [](void *) {};
  auto params = whisper_vad_default_context_params();
  params.n_threads = threads;
  params.use_gpu = false;
  return whisper_vad_init_with_params(&loader, params);
}

// Cuts [samples] down to where someone talks: in a room without talking,
// Whisper makes sentences up.
std::vector<Talk> keep_talking(whisper_vad_context * vad,
                               std::vector<float> * samples) {
  auto params = whisper_vad_default_params();
  // Rather some noise kept than a quiet voice lost.
  params.threshold = 0.35f;
  params.min_speech_duration_ms = 200;
  params.min_silence_duration_ms = 1000;
  params.speech_pad_ms = 300;
  whisper_vad_segments * found = whisper_vad_segments_from_samples(
      vad, params, samples->data(), static_cast<int>(samples->size()));
  std::vector<Talk> talks;
  if (found == nullptr) {
    // Better all of it than nothing.
    return {{0, static_cast<int64_t>(samples->size()), 0}};
  }
  const auto size = static_cast<int64_t>(samples->size());
  int64_t at = 0;
  for (int i = 0; i < whisper_vad_segments_n_segments(found); i++) {
    // In hundredths of a second.
    const auto t0 = whisper_vad_segments_get_segment_t0(found, i);
    const auto t1 = whisper_vad_segments_get_segment_t1(found, i);
    const int64_t from =
        std::max(static_cast<int64_t>(t0 * kRate / 100),
                 talks.empty() ? int64_t{0} : talks.back().to);
    const int64_t to = std::min(static_cast<int64_t>(t1 * kRate / 100), size);
    if (to <= from) continue;
    std::copy(samples->begin() + from, samples->begin() + to,
              samples->begin() + at);
    talks.push_back({from, to, at});
    at += to - from;
  }
  whisper_vad_free_segments(found);
  samples->resize(at);
  return talks;
}

// Where sample [at] of the kept sound was in the piece. The quiet around a
// cut is nobody's: a line that starts in it belongs to the talk after the
// cut, and one that ends in it to the talk before.
int64_t original(const std::vector<Talk> & talks, int64_t at, bool end) {
  constexpr int64_t quiet = kRate * 4 / 10;
  int64_t where = 0;
  for (const auto & t : talks) {
    if (t.at > 0 && (end ? at <= t.at + quiet : at < t.at - quiet)) break;
    where = std::clamp(t.from + at - t.at, t.from, t.to);
  }
  return where;
}

}  // namespace

struct os_job {
  std::atomic<bool> cancelled{false};
  std::atomic<int> progress{0};
  // Where the piece being transcribed lies in the whole recording, and the
  // part of it that Whisper is at.
  int64_t piece_from = 0;
  int64_t part_from = 0;
  int64_t part_length = 0;
  int64_t total = 1;
  std::string result;
};

namespace {

bool abort_now(void * data) {
  return static_cast<os_job *>(data)->cancelled.load();
}

void on_progress(whisper_context *, whisper_state *, int percent, void * data) {
  auto * job = static_cast<os_job *>(data);
  const int64_t done = job->part_from + job->part_length * percent / 100;
  // Trying a piece again as another language must not move it back.
  const int now = static_cast<int>(done * 100 / job->total);
  if (now > job->progress.load()) job->progress = std::min(now, 99);
}

bool transcribe(whisper_context * context, os_job * job,
                const std::vector<float> & samples,
                const std::vector<Talk> & talks, const std::string & language,
                int threads, Heard * out) {
  auto params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
  params.n_threads = threads;
  params.language = language.c_str();
  params.print_progress = false;
  params.print_realtime = false;
  params.print_timestamps = false;
  params.print_special = false;
  // Tries to sample again only when a line looks wrong, one try each.
  params.greedy.best_of = 1;
  params.suppress_nst = true;
  // Shown its own last lines, Whisper can get stuck repeating them until the
  // piece ends, dropping everything said meanwhile.
  params.n_max_text_ctx = 0;
  params.abort_callback = abort_now;
  params.abort_callback_user_data = job;
  params.progress_callback = on_progress;
  params.progress_callback_user_data = job;
  double sum = 0;
  double length = 0;
  const auto size = static_cast<int64_t>(samples.size());
  std::vector<float> view;
  for (int64_t start = 0, end = 0; start < size; start = end) {
    end = size - start <= kView
              ? size
              : quietest(samples, start + kView / 2, start + kView);
    const int64_t first = original(talks, start, false);
    const int64_t last = original(talks, end, true);
    job->part_from = job->piece_from + first;
    job->part_length = last - first;
    view.assign(samples.begin() + start, samples.begin() + end);
    // whisper.cpp turns down anything shorter than a tenth of a second.
    if (view.size() < kRate) view.resize(kRate, 0.0f);
    if (whisper_full(context, params, view.data(),
                     static_cast<int>(view.size())) != 0) {
      return false;
    }
    const int64_t offset = job->piece_from * 1000 / kRate;
    for (int i = 0; i < whisper_full_n_segments(context); i++) {
      // Whisper counts in hundredths of a second.
      constexpr int64_t step = kRate / 100;
      const int64_t t0 =
          std::min(start + whisper_full_get_segment_t0(context, i) * step, end);
      const int64_t t1 =
          std::min(start + whisper_full_get_segment_t1(context, i) * step, end);
      const int64_t from = original(talks, t0, false) * 1000 / kRate;
      const int64_t to =
          std::max(from, original(talks, t1, true) * 1000 / kRate);
      const char * text = whisper_full_get_segment_text(context, i);
      // More words than anyone could say in that time: Whisper lost its
      // place and hears the same stretch again right after, so it would be
      // there twice.
      std::istringstream in(text);
      const auto words =
          std::distance(std::istream_iterator<std::string>(in), {});
      if (words >= 4 && to - from < words * 50) continue;
      out->segments.push_back({offset + from, offset + to, text});
      double plog = 0;
      int counted = 0;
      for (int t = 0; t < whisper_full_n_tokens(context, i); t++) {
        const auto token = whisper_full_get_token_data(context, i, t);
        if (token.id >= whisper_token_eot(context)) continue;
        plog += token.plog;
        counted++;
      }
      if (counted == 0) continue;
      const double seconds =
          std::max(static_cast<double>(to - from) / 1000, 0.1);
      sum += plog / counted * seconds;
      length += seconds;
    }
  }
  out->any = length > 0;
  out->sure = length > 0 ? sum / length : 0;
  return true;
}

// The language of [samples] as an ISO code, or "" when it can't be told.
std::string detect(whisper_context * context, const std::vector<float> & samples,
                   int threads) {
  const auto count = std::min<size_t>(samples.size(), 30 * kRate);
  if (whisper_pcm_to_mel(context, samples.data(), static_cast<int>(count),
                         threads) != 0) {
    return "";
  }
  const int id = whisper_lang_auto_detect(context, 0, threads, nullptr);
  return id < 0 ? "" : whisper_lang_str(id);
}

}  // namespace

os_job * os_new(void) { return new os_job(); }
void os_free(os_job * job) { delete job; }
void os_cancel(os_job * job) { job->cancelled = true; }
int32_t os_progress(os_job * job) { return job->progress.load(); }
const char * os_result(os_job * job) { return job->result.c_str(); }

int32_t os_run(os_job * job, const char * model_path, const char * pcm_path,
               const char * language, const char * lib_dir) {
  whisper_log_set(quiet_log, nullptr);
  const std::string cpu = load_cpu(lib_dir);
  if (cpu.empty()) {
    log_line("no processor library could be loaded");
    return 2;
  }

  FILE * file = std::fopen(pcm_path, "rb");
  if (file == nullptr) return 3;
  struct stat info {};
  fstat(fileno(file), &info);
  job->total = info.st_size / 2;
  if (job->total < kRate / 10) {
    std::fclose(file);
    return 3;
  }

  auto params = whisper_context_default_params();
  params.use_gpu = false;
  whisper_context * context =
      whisper_init_from_file_with_params(model_path, params);
  if (context == nullptr) {
    std::fclose(file);
    return 2;
  }

  const int threads = thread_count();
  log_line("using " + cpu + " with " + std::to_string(threads) + " threads");
  whisper_vad_context * vad = load_vad(threads);
  if (vad == nullptr) {
    std::fclose(file);
    whisper_free(context);
    return 2;
  }
  std::string spoken = language;
  const bool guessed = spoken.empty();
  int code = 0;
  std::vector<Segment> all;
  std::vector<float> samples;
  std::vector<int16_t> raw;
  int64_t from = 0;
  bool first = true;
  while (from < job->total && code == 0) {
    const int64_t want = std::min(kPiece, job->total - from);
    raw.resize(want);
    std::fseek(file, static_cast<long>(from * 2), SEEK_SET);
    raw.resize(std::fread(raw.data(), 2, want, file));
    if (raw.empty()) {
      code = 3;
      break;
    }
    samples.resize(raw.size());
    for (size_t i = 0; i < raw.size(); i++) {
      samples[i] = static_cast<float>(raw[i]) / 32768.0f;
    }
    if (from + static_cast<int64_t>(samples.size()) < job->total) {
      const auto size = static_cast<int64_t>(samples.size());
      samples.resize(quietest(samples, size - kSeam, size));
    }
    job->piece_from = from;
    from += static_cast<int64_t>(samples.size());
    const auto talks = keep_talking(vad, &samples);
    if (samples.empty()) continue;

    // The same rules as the server (index.ts, language_check.ts): Urdu taken
    // for Hindi is Urdu, and unsure English is tried as Urdu too.
    if (spoken.empty()) {
      spoken = detect(context, samples, threads);
      if (spoken == "hi") spoken = "ur";
      if (spoken.empty()) spoken = "en";
      // The model was trained on for Urdu and lost the other languages.
      if (spoken != "ur" && spoken != "en") {
        code = 5;
        break;
      }
    }
    Heard heard;
    if (!transcribe(context, job, samples, talks, spoken, threads, &heard)) {
      code = job->cancelled ? 1 : 4;
      break;
    }
    if (first && guessed && spoken == "en" && heard.any && heard.sure < -0.3) {
      Heard urdu;
      if (!transcribe(context, job, samples, talks, "ur", threads, &urdu)) {
        code = job->cancelled ? 1 : 4;
        break;
      }
      if (urdu.any && urdu.sure > heard.sure && !looping(urdu)) {
        heard = urdu;
        spoken = "ur";
      }
    }
    if (heard.any) first = false;
    all.insert(all.end(), heard.segments.begin(), heard.segments.end());
  }
  std::fclose(file);
  whisper_vad_free(vad);
  whisper_free(context);
  if (job->cancelled) return 1;
  if (code != 0) return code;

  std::ostringstream json;
  json << "{\"language\":\"" << escaped(spoken) << "\",\"cpu\":\""
       << escaped(cpu) << "\",\"segments\":[";
  for (size_t i = 0; i < all.size(); i++) {
    if (i > 0) json << ',';
    json << "{\"s\":" << all[i].start_ms << ",\"e\":" << all[i].end_ms
         << ",\"t\":\"" << escaped(all[i].text) << "\"}";
  }
  json << "]}";
  job->result = json.str();
  job->progress = 100;
  return 0;
}
