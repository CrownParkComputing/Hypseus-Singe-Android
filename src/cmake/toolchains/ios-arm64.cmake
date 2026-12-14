# Cross-compile toolchain for device arm64 iOS builds inside mobaiapp/iosbox.
# The project is expected to be mounted at /proj in that container.
set(CMAKE_SYSTEM_NAME iOS)
set(CMAKE_OSX_ARCHITECTURES arm64)
set(CMAKE_OSX_DEPLOYMENT_TARGET 13.0)
set(CMAKE_OSX_SYSROOT /root/.iosbox/sdk/darwin.artifactbundle/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk)

set(CMAKE_C_COMPILER /proj/build-ios/toolchain/clang)
set(CMAKE_CXX_COMPILER /proj/build-ios/toolchain/clang++)
set(CMAKE_C_FLAGS_INIT "-target arm64-apple-ios13.0")
set(CMAKE_CXX_FLAGS_INIT "-target arm64-apple-ios13.0")
set(CMAKE_OBJC_FLAGS_INIT "-target arm64-apple-ios13.0")
set(CMAKE_OBJC_FLAGS "-target arm64-apple-ios13.0" CACHE STRING "" FORCE)
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

set(CMAKE_FIND_ROOT_PATH /root/.iosbox/sdk/darwin.artifactbundle/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
