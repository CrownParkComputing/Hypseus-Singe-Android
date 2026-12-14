#import <Foundation/Foundation.h>
#include <stdint.h>

/*
 * Apple's compiler normally emits this symbol from compiler-rt. The Linux
 * iPhoneOS SDK used for the Retro-Bluth cross build has headers and TBD
 * system libraries but no compiler-rt archive, so provide the small runtime
 * query SDL needs here.
 */
int __isPlatformVersionAtLeast(uint32_t platform, uint32_t major, uint32_t minor, uint32_t subminor) {
    /* LLVM platform 2 is iOS. Other Apple platforms are not relevant here;
       answer conservatively rather than pretending support exists. */
    if (platform != 2) return 0;

    NSOperatingSystemVersion version = [[NSProcessInfo processInfo] operatingSystemVersion];
    if ((uint32_t)version.majorVersion != major) {
        return (uint32_t)version.majorVersion > major;
    }
    if ((uint32_t)version.minorVersion != minor) {
        return (uint32_t)version.minorVersion > minor;
    }
    return (uint32_t)version.patchVersion >= subminor;
}
