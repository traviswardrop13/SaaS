#ifndef SONA_AUDIO_GUARD_H
#define SONA_AUDIO_GUARD_H

#include <stdbool.h>

#if __APPLE__
/// Runs the block. False if Apple's code raised an exception, which Swift
/// cannot catch and which would otherwise close the app.
bool SonaAudioAttempt(void (__attribute__((noescape)) ^ _Nonnull work)(void));
#endif

#endif
