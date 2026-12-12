// Keeps the Phonon entry points the Dart side looks up with
// DynamicLibrary.process() (lib/src/bindings.dart) alive.
//
// The runtime is vendored as a static archive (Frameworks/PhononCore.xcframework);
// without a reference the linker would drop its objects, and dead-stripping
// would remove the symbols, so dlsym() could not find them at runtime. The
// `used` array below references each one from this pod's object code.
// Keep it in sync with the lookups in bindings.dart.

#include <stdbool.h>
#include <stdint.h>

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
