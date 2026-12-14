cmake_minimum_required(VERSION 3.10)

set(PKG_VERSION "v2.12.1")

project(hypseus C CXX ASM)

if(IOS)
    enable_language(OBJC)
endif()

option(BENCHMARK        "Benchmark"             OFF)
option(DEBUG            "Debug"                 OFF)
option(VLDP_DEBUG       "VLDP Debug"            OFF)
option(CPU_DEBUG        "CPU Debug"             OFF)
option(BUILD_SINGE      "Singe"                 ON)
option(BUILDBOT         "Buildbot"              OFF)
option(ASAN             "Address Sanitizer"     OFF)

# Abstract out -espath ES extension: Use .hypseus NOT .daphne
option(ABSTRACT_SINGE   "Redefine Singe LUA Rewrites"     ON)

if (NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE "Release")
endif()

if (UNIX)
  if (CMAKE_SIZEOF_VOID_P EQUAL 4)
      message(STATUS "Compiling with 64-bit file/time support")
      add_compile_definitions(
          _FILE_OFFSET_BITS=64
          _TIME_BITS=64
      )
  endif()
endif()

set(DOWNLOAD_ARGS)
if (CMAKE_VERSION VERSION_GREATER_EQUAL "3.24.0")
    list(APPEND DOWNLOAD_ARGS DOWNLOAD_EXTRACT_TIMESTAMP TRUE)
endif()

add_compile_options(-Wall)

if (ASAN)
    add_compile_options(-fsanitize=address -fno-omit-frame-pointer -g)
endif()

list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake/modules")

include(TargetArch)
target_architecture(CMAKE_TARGET_ARCHITECTURES)

# Config.h defines
string(TOUPPER ${CMAKE_SYSTEM_NAME} TARGET_SYSTEM)
string(CONCAT TARGET_SYSTEM TARGET_ ${TARGET_SYSTEM})
string(TOUPPER ${CMAKE_TARGET_ARCHITECTURES} TARGET_ARCH)
string(CONCAT TARGET_ARCH TARGET_ ${TARGET_ARCH})

include(GNUInstallDirs)
include(GetGitRevisionDescription)
include(InstallRequiredSystemLibraries)
include(FindPkgConfig)
include(ExternalProject)
include(BuildLibMPEG2)

set (CMAKE_CXX_STANDARD 11)

if (NOT ANDROID AND NOT IOS)
    PKG_SEARCH_MODULE(SDL2 REQUIRED sdl2)
    PKG_SEARCH_MODULE(SDL2_TTF REQUIRED SDL2_ttf)
    PKG_SEARCH_MODULE(SDL2_MIXER REQUIRED SDL2_mixer)
else()
    if(ANDROID)
        # Android 15+ can run with 16KB pages; ensure produced ELF segments are aligned.
        add_link_options(-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384)
    endif()
    include(BuildAndroidDeps)
endif()
build_libmpeg2( )

message(STATUS "Target: ${CMAKE_SYSTEM_NAME} ${CMAKE_TARGET_ARCHITECTURES}")

git_describe(VER_TAG --tags --abbrev=0)
if("${VER_TAG}" MATCHES "-NOTFOUND")
    set(VER_TAG  ${PKG_VERSION})
    set(VER_GIT_COUNT "0")
else()
    git_revlist(VER_GIT_COUNT --count ${VER_TAG}..HEAD)
endif()
string(REGEX REPLACE "^v" "" RESULT ${VER_TAG})
string(REGEX REPLACE "[-\\.]" ";" RESULT ${RESULT})
list(GET RESULT 0 VER_MAJOR)
list(GET RESULT 1 VER_MINOR)
list(GET RESULT 2 VER_PATCH)
if(NOT "${VER_GIT_COUNT}" EQUAL "0")
    set(VER_TAG "${VER_TAG}-${VER_GIT_COUNT}")
endif()
git_describe(VER_GIT_DIRTY --always --dirty)
if("${VER_GIT_DIRTY}" MATCHES "-dirty")
    set(VER_TAG "${VER_TAG}-dirty")
endif()
message(STATUS "Version: ${VER_TAG}")

include_directories(
    ${PROJECT_BINARY_DIR} # config.h
    ${SDL2_INCLUDE_DIRS}
)

if(ANDROID OR IOS)
    include_directories(
        ${SDL2_TTF_INCLUDE_DIRS}
        ${SDL2_IMAGE_INCLUDE_DIRS}
        ${SDL2_MIXER_INCLUDE_DIRS}
    )
endif()

if( "${CMAKE_TARGET_ARCHITECTURES}" MATCHES "i386" )
    enable_language( ASM )
    set(can_use_assembler TRUE)
endif()

configure_file(
    "${PROJECT_SOURCE_DIR}/config.h.in"
    "${PROJECT_BINARY_DIR}/config.h"
)

add_subdirectory(3rdparty)

add_subdirectory(cpu)
add_subdirectory(game)
add_subdirectory(manymouse)
add_subdirectory(io)
add_subdirectory(ldp-in)
add_subdirectory(ldp-out)
add_subdirectory(scoreboard)
add_subdirectory(sound)
add_subdirectory(timer)
add_subdirectory(video)
add_subdirectory(vldp)

add_dependencies( vldp libmpeg2 )
add_dependencies( ldp-out vldp )
add_dependencies( game vldp )
add_dependencies( sound vldp )

if(NOT ANDROID AND NOT IOS)
    find_package(SDL2 REQUIRED)
    find_package(SDL2_TTF REQUIRED)
    find_package(SDL2_IMAGE REQUIRED)
    find_package(SDL2_MIXER REQUIRED)
    find_package(Vorbis REQUIRED)
endif()

if(APPLE AND NOT IOS)
    set( SDL2_LIBRARIES ${SDL2_LIBRARY} )
endif()

set(HYPSEUS_MAIN_SOURCES
    hypseus.cpp
    globals.h
)

if(ANDROID)
    list(APPEND HYPSEUS_MAIN_SOURCES android/hypseus_android_jni.cpp)
    add_library(hypseus SHARED ${HYPSEUS_MAIN_SOURCES})
elseif(IOS)
    if(NOT CMAKE_HOST_APPLE)
        list(APPEND HYPSEUS_MAIN_SOURCES ios/hypseus_ios_compat.m)
    endif()
    add_library(hypseus SHARED ${HYPSEUS_MAIN_SOURCES})
    set_target_properties(hypseus PROPERTIES
        OUTPUT_NAME hypseus
        MACOSX_RPATH ON
        INSTALL_NAME_DIR "@rpath"
    )
else()
    add_executable(hypseus ${HYPSEUS_MAIN_SOURCES})
endif()

target_link_libraries( hypseus plog io timer sound video cpu game
    ${Vorbis_Enc_LIBRARY}
    ${OGG_LIBRARIES}
    ${VORBISFILE_LIBRARIES}
    ${Vorbis_File_LIBRARY}
    ${LIBZIP_LIBRARY}
)
if(ANDROID)
    # SDL2 family and audio libs linked from FetchContent-built static targets.
    target_link_libraries( hypseus
        vorbisfile vorbisenc vorbis ogg zip
        SDL2-static ${SDL2_TTF_LIBRARY} SDL2_image SDL2_mixer
        android log
    )
elseif(IOS)
    # Same statically linked dependency set as Android, without the Android
    # system libraries. SDL propagates the required Apple frameworks itself.
    target_link_libraries( hypseus
        vorbisfile vorbisenc vorbis ogg zip
        SDL2-static ${SDL2_TTF_LIBRARY} SDL2_image SDL2_mixer
        "-framework ImageIO" "-framework MobileCoreServices"
    )
else()
    target_link_libraries( hypseus
        Vorbis::vorbis
        ${SDL2_LIBRARIES}
        ${SDL2_TTF_LIBRARY}
        ${SDL2_MIXER_LIBRARY}
        ${SDL2_IMAGE_LIBRARY}
    )
endif()

if(ASAN)
    target_link_options(hypseus PRIVATE -fsanitize=address -fno-omit-frame-pointer -g)
endif()

#[[
set_source_files_properties( testvldp.cpp PROPERTIES COMPILE_FLAGS -DSHOW_FRAMES)
add_executable( testvldp testvldp.cpp )
target_link_libraries( testvldp video vldp ${SDL2_LIBRARIES} ${SDL2_TTF_LIBRARY} ${SDL2_MIXER_LIBRARY} ${SDL2IMAGE_LIBRARY})
]]

if(BUILDBOT)
    add_custom_command( TARGET hypseus
        POST_BUILD
	COMMAND ${CMAKE_STRIP} $<TARGET_FILE:hypseus>
        COMMAND ${CMAKE_COMMAND} -E remove -f hypseus.zip
        COMMAND 7za a -mpass=4 -mfb=255 -y -tzip hypseus.zip $<TARGET_FILE:hypseus>
        COMMAND ${CMAKE_COMMAND} -E md5sum hypseus.zip > hypseus.md5
        COMMENT "Create zip and md5 for buildbot")
endif()

set(CPACK_PACKAGE_NAME "Hypseus Singe")
set(CPACK_PACKAGE_DESCRIPTION_SUMMARY "Hypseus Singe - Arcade Laserdisc Emulator")
set(CPACK_PACKAGE_VENDOR "DirtBagXon")
set(CPACK_PACKAGE_CONTACT "hypseus@users.noreply.github.com")
set(CPACK_PACKAGE_VERSION "${VER_TAG}")
set(CPACK_PACKAGE_VERSION_MAJOR "${VER_MAJOR}")
set(CPACK_PACKAGE_VERSION_MINOR "${VER_MINOR}")
set(CPACK_PACKAGE_VERSION_PATCH "${VER_PATCH}")

include(CPack)
