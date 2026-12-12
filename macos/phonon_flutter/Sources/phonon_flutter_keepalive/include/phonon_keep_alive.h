#ifndef PHONON_KEEP_ALIVE_H
#define PHONON_KEEP_ALIVE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Number of Phonon entry points kept alive. The plugin calls it once at
/// registration, so the linker keeps PhononKeepAlive.c, and through it the
/// runtime's ptts_* symbols that the Dart side looks up with dlsym.
int32_t phonon_flutter_keep_alive(void);

#ifdef __cplusplus
}
#endif

#endif
