// Keeps the Phonon runtime loaded, so the entry points the Dart side looks up
// with DynamicLibrary.process() (lib/src/bindings.dart) are found.
//
// The runtime is a dynamic framework (Frameworks/PhononCore.xcframework). The
// references below make the app link it whatever its linker settings (a
// framework nothing references can be left out with -dead_strip_dylibs), so
// dyld loads it at launch, and dlsym finds its exported ptts_* symbols. The
// plugin calls phonon_flutter_keep_alive() when it registers, so this object
// file is linked in too. Keep the list in sync with bindings.dart.

#include <stdbool.h>
#include <stdint.h>

#include "phonon_keep_alive.h"

extern void *ptts_new(const char *dir, uint32_t unit, const char *lang);
extern bool ptts_speak(void *h, const char *text, void *cb, void *user, void *out);
extern const char *ptts_voices(const void *h);
extern bool ptts_set_voice(void *h, const char *name);
extern bool ptts_set_language(void *h, const char *lang);
extern const char *ptts_languages(const void *h);
extern bool ptts_set_temperature(void *h, float temperature);
extern void ptts_set_seed(void *h, uint64_t seed);
extern const char *ptts_last_error(const void *h);
extern void ptts_free(void *h);

__attribute__((used, visibility("default")))
const void *const phonon_keep_alive[] = {
    (const void *)&ptts_new,
    (const void *)&ptts_speak,
    (const void *)&ptts_voices,
    (const void *)&ptts_set_voice,
    (const void *)&ptts_set_language,
    (const void *)&ptts_languages,
    (const void *)&ptts_set_temperature,
    (const void *)&ptts_set_seed,
    (const void *)&ptts_last_error,
    (const void *)&ptts_free,
};

int32_t phonon_flutter_keep_alive(void) {
    return (int32_t)(sizeof(phonon_keep_alive) / sizeof(phonon_keep_alive[0]));
}
