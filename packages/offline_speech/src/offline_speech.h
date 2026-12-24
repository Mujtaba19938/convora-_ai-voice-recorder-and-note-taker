// Speech to text for a whole recording, over whisper.cpp.
#ifndef OFFLINE_SPEECH_H
#define OFFLINE_SPEECH_H

#include <stdint.h>

#define OS_EXPORT extern "C" __attribute__((visibility("default"))) __attribute__((used))

struct os_job;

// One transcription. os_progress, os_cancel are safe to call from another
// thread while os_run works; free the job only after os_run returned.
OS_EXPORT os_job * os_new(void);
OS_EXPORT void os_free(os_job * job);
OS_EXPORT void os_cancel(os_job * job);
// 0 to 100.
OS_EXPORT int32_t os_progress(os_job * job);

// Transcribes [pcm_path], 16 kHz mono signed 16-bit samples with no header,
// with the ggml model at [model_path]. [language] is an ISO 639-1 code, or
// "" to detect it. [lib_dir] is where the processor libraries are, or "" to
// load them by name, as on Android. Blocks until done.
//
// Returns 0 when done, 1 when cancelled, 2 when the model can't be loaded,
// 3 when the sound can't be read, 4 when transcribing failed, 5 when
// [language] is "" and it's neither Urdu nor English.
OS_EXPORT int32_t os_run(os_job * job, const char * model_path,
                         const char * pcm_path, const char * language,
                         const char * lib_dir);

// {"language": "ur", "cpu": "…", "segments": [{"s": ms, "e": ms, "t": "…"}]}
// after os_run returned 0. Belongs to the job.
OS_EXPORT const char * os_result(os_job * job);

#endif
