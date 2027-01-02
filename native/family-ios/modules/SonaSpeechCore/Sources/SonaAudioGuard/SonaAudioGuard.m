#include "SonaAudioGuard.h"

#if __APPLE__
#import <Foundation/Foundation.h>

bool SonaAudioAttempt(void (__attribute__((noescape)) ^ _Nonnull work)(void)) {
    @try {
        work();
        return true;
    } @catch (NSException *problem) {
        NSLog(@"Sona audio: %@ %@", problem.name, problem.reason);
        return false;
    }
}
#endif
