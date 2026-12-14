############################################################
# BuildAndroidDeps.cmake
# Builds SDL2 family, libogg, libvorbis and libzip from source
# for Android using FetchContent (no autotools required).
############################################################

include(FetchContent)

# Prefer the Android app-local dependency cache first, then fall back to the
# historical root cache location.
set(HYPSEUS_ANDROID_DEPS_CACHE "")
set(_hypseus_android_deps_candidates
    "${CMAKE_SOURCE_DIR}/../../../../build-android-arm64/_deps"
    "${CMAKE_CURRENT_SOURCE_DIR}/../build-android-arm64/_deps"
)

foreach(_deps_candidate IN LISTS _hypseus_android_deps_candidates)
    if(EXISTS "${_deps_candidate}")
        set(HYPSEUS_ANDROID_DEPS_CACHE "${_deps_candidate}")
        break()
    endif()
endforeach()

if(HYPSEUS_ANDROID_DEPS_CACHE STREQUAL "")
    # Keep behavior deterministic even when cache folder is absent.
    set(HYPSEUS_ANDROID_DEPS_CACHE "${CMAKE_CURRENT_SOURCE_DIR}/../build-android-arm64/_deps")
endif()

function(hypseus_fetchcontent_declare name cache_dir archive_url)
    if(EXISTS "${HYPSEUS_ANDROID_DEPS_CACHE}/${cache_dir}/CMakeLists.txt")
        FetchContent_Declare(${name}
            SOURCE_DIR "${HYPSEUS_ANDROID_DEPS_CACHE}/${cache_dir}"
        )
    else()
        FetchContent_Declare(${name}
            URL "${archive_url}"
        )
    endif()
endfunction()

# Ensure SDL2_SHARED stays OFF globally so SDL2_ttf's INTERFACE_SDL2_SHARED
# property agrees with the SDL2-static target that hypseus links against.
set(SDL2_SHARED OFF CACHE BOOL "" FORCE)

# ---- SDL2 ----
hypseus_fetchcontent_declare(SDL2
    sdl2-src
    https://github.com/libsdl-org/SDL/archive/refs/tags/release-2.30.9.zip
)
set(SDL_SHARED OFF CACHE BOOL "" FORCE)
set(SDL_STATIC ON  CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(SDL2)

# iOS: SDL2's UIKit backend creates its window sceneless and it never becomes
# visible on modern iOS; patch the fetched sources before they are compiled.
# The patch script is idempotent, so cached source trees are fine too.
if(IOS)
    FetchContent_GetProperties(SDL2)
    execute_process(
        COMMAND bash "${CMAKE_CURRENT_SOURCE_DIR}/../tools/patch-sdl-uikit.sh" "${sdl2_SOURCE_DIR}"
        RESULT_VARIABLE _sdl_patch_result
    )
    if(NOT _sdl_patch_result EQUAL 0)
        message(FATAL_ERROR "patch-sdl-uikit.sh failed")
    endif()
endif()

# ---- SDL2_image ----
hypseus_fetchcontent_declare(SDL2_image
    sdl2_image-src
    https://github.com/libsdl-org/SDL_image/archive/refs/tags/release-2.8.3.zip
)
set(SDL2IMAGE_SAMPLES OFF CACHE BOOL "" FORCE)
set(SDL2IMAGE_SDL2_SHARED OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(SDL2_image)
if(TARGET SDL2_image)
    set_property(TARGET SDL2_image PROPERTY INTERFACE_SDL2_SHARED 0)
endif()

# ---- SDL2_ttf ----
if(EXISTS "${HYPSEUS_ANDROID_DEPS_CACHE}/sdl2_ttf-src/CMakeLists.txt")
    FetchContent_Declare(SDL2_ttf
        SOURCE_DIR "${HYPSEUS_ANDROID_DEPS_CACHE}/sdl2_ttf-src"
    )
else()
    # SDL_ttf is built from an archive to avoid live git clone failures on CI.
    FetchContent_Declare(SDL2_ttf
        URL https://github.com/libsdl-org/SDL_ttf/archive/refs/tags/release-2.22.0.zip
    )
endif()
set(SDL2TTF_SAMPLES OFF CACHE BOOL "" FORCE)
set(SDL2TTF_SDL2_SHARED OFF CACHE BOOL "" FORCE)
set(SDL2TTF_VENDORED ON CACHE BOOL "" FORCE)
FetchContent_GetProperties(SDL2_ttf)
if(NOT sdl2_ttf_POPULATED)
    FetchContent_Populate(SDL2_ttf)
endif()

if(NOT EXISTS "${sdl2_ttf_SOURCE_DIR}/external/freetype/CMakeLists.txt")
    FetchContent_Declare(SDL2_ttf_freetype
        URL https://github.com/libsdl-org/freetype/archive/refs/heads/VER-2-13-3-SDL.zip
    )
    FetchContent_GetProperties(SDL2_ttf_freetype)
    if(NOT sdl2_ttf_freetype_POPULATED)
        FetchContent_Populate(SDL2_ttf_freetype)
    endif()
    file(MAKE_DIRECTORY "${sdl2_ttf_SOURCE_DIR}/external/freetype")
    file(COPY "${sdl2_ttf_freetype_SOURCE_DIR}/" DESTINATION "${sdl2_ttf_SOURCE_DIR}/external/freetype")
endif()

if(NOT EXISTS "${sdl2_ttf_SOURCE_DIR}/external/harfbuzz/CMakeLists.txt")
    FetchContent_Declare(SDL2_ttf_harfbuzz
        URL https://github.com/libsdl-org/harfbuzz/archive/refs/heads/8.5.0-SDL.zip
    )
    FetchContent_GetProperties(SDL2_ttf_harfbuzz)
    if(NOT sdl2_ttf_harfbuzz_POPULATED)
        FetchContent_Populate(SDL2_ttf_harfbuzz)
    endif()
    file(MAKE_DIRECTORY "${sdl2_ttf_SOURCE_DIR}/external/harfbuzz")
    file(COPY "${sdl2_ttf_harfbuzz_SOURCE_DIR}/" DESTINATION "${sdl2_ttf_SOURCE_DIR}/external/harfbuzz")
endif()

# Prefer the standard path first.
FetchContent_MakeAvailable(SDL2_ttf)

# In some Android/Gradle+CMake 3.22 configurations, MakeAvailable can finish
# without registering the expected SDL2_ttf targets in the parent scope.
# Explicitly add the populated source tree as a fallback.
if(NOT TARGET SDL2_ttf AND NOT TARGET SDL2_ttf::SDL2_ttf AND NOT TARGET SDL2_ttf-static AND NOT TARGET SDL::ttf)
    if(EXISTS "${sdl2_ttf_SOURCE_DIR}/CMakeLists.txt")
        add_subdirectory("${sdl2_ttf_SOURCE_DIR}" "${sdl2_ttf_BINARY_DIR}" EXCLUDE_FROM_ALL)
    endif()
endif()

set(_HYPSEUS_SDL2_TTF_TARGET "")
set(_HYPSEUS_SDL2_TTF_CANDIDATES
    SDL2_ttf
    SDL2_ttf::SDL2_ttf
    SDL2_ttf::SDL2_ttf-static
    SDL2_ttf-static
    SDL::ttf
)

foreach(_ttf_candidate IN LISTS _HYPSEUS_SDL2_TTF_CANDIDATES)
    if(TARGET ${_ttf_candidate})
        set(_HYPSEUS_SDL2_TTF_TARGET ${_ttf_candidate})
        break()
    endif()
endforeach()

if(_HYPSEUS_SDL2_TTF_TARGET STREQUAL "")
    # Some SDL_ttf packaging variants expose only namespace aliases. Probe all
    # known targets and pick a stable candidate if present.
    get_property(_hypseus_all_targets GLOBAL PROPERTY TARGETS)
    set(_hypseus_ttf_targets "")
    foreach(_hypseus_target IN LISTS _hypseus_all_targets)
        if(_hypseus_target MATCHES "(^|::)(SDL2_)?ttf($|[-_:])|SDL2_ttf")
            list(APPEND _hypseus_ttf_targets ${_hypseus_target})
        endif()
    endforeach()

    if(_hypseus_ttf_targets)
        # Prefer concrete library targets over aliases, but accept either.
        list(FIND _hypseus_ttf_targets "SDL2_ttf" _hypseus_idx)
        if(NOT _hypseus_idx EQUAL -1)
            set(_HYPSEUS_SDL2_TTF_TARGET SDL2_ttf)
        else()
            list(FIND _hypseus_ttf_targets "SDL2_ttf::SDL2_ttf" _hypseus_idx)
            if(NOT _hypseus_idx EQUAL -1)
                set(_HYPSEUS_SDL2_TTF_TARGET SDL2_ttf::SDL2_ttf)
            else()
                list(GET _hypseus_ttf_targets 0 _HYPSEUS_SDL2_TTF_TARGET)
            endif()
        endif()
        message(STATUS "Resolved SDL2_ttf target dynamically as '${_HYPSEUS_SDL2_TTF_TARGET}'")
    endif()
endif()

if(_HYPSEUS_SDL2_TTF_TARGET STREQUAL "")
    get_property(_hypseus_all_targets GLOBAL PROPERTY TARGETS)
    message(FATAL_ERROR
        "SDL2_ttf target not found after FetchContent_MakeAvailable. "
        "Known targets: ${_hypseus_all_targets}"
    )
endif()

if(TARGET ${_HYPSEUS_SDL2_TTF_TARGET})
    set_property(TARGET ${_HYPSEUS_SDL2_TTF_TARGET} PROPERTY INTERFACE_SDL2_SHARED 0)
endif()

# Force ogg/vorbis static so they merge into libhypseus.so (avoids separate
# .so files that exhaust mmap regions and trigger RELRO "Out of memory").
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)

# ---- libogg (must be before SDL2_mixer to win the target-name race) ----
hypseus_fetchcontent_declare(libogg
    libogg-src
    https://github.com/xiph/ogg/archive/refs/tags/v1.3.5.zip
)
FetchContent_MakeAvailable(libogg)

# ---- libvorbis ----
hypseus_fetchcontent_declare(libvorbis
    libvorbis-src
    https://github.com/xiph/vorbis/archive/refs/tags/v1.3.7.zip
)
FetchContent_MakeAvailable(libvorbis)

# ---- SDL2_mixer ----
# Use stb_vorbis (built-in) and disable Opus so SDL2_mixer does NOT vendor its
# own libogg, which would conflict with the ogg target created above.
hypseus_fetchcontent_declare(SDL2_mixer
    sdl2_mixer-src
    https://github.com/libsdl-org/SDL_mixer/archive/refs/tags/release-2.8.0.zip
)
set(SDL2MIXER_SAMPLES       OFF CACHE BOOL "" FORCE)
set(SDL2MIXER_VORBIS        "STB" CACHE STRING "" FORCE)   # stb_vorbis, no libogg needed
set(SDL2MIXER_VORBIS_STB    ON  CACHE BOOL "" FORCE)
set(SDL2MIXER_OPUS          OFF CACHE BOOL "" FORCE)       # Opus also vendors ogg
set(SDL2MIXER_VENDORED       ON  CACHE BOOL "" FORCE)       # Match Android: no system FluidSynth/etc.
set(SDL2MIXER_CMD           OFF CACHE BOOL "" FORCE)       # No external music player process on embedded targets
set(SDL2MIXER_MIDI_NATIVE   OFF CACHE BOOL "" FORCE)       # no CoreAudio MIDI on iOS; timidity covers MIDI files
set(SDL2MIXER_OGG_VENDORED  OFF CACHE BOOL "" FORCE)       # don't vendor libogg
set(SDL2MIXER_WAVPACK       OFF CACHE BOOL "" FORCE)
set(SDL2MIXER_FLAC          OFF CACHE BOOL "" FORCE)
set(SDL2MIXER_MOD           OFF CACHE BOOL "" FORCE)
set(SDL2MIXER_SDL2_SHARED   OFF CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(SDL2_mixer)
if(TARGET SDL2_mixer)
    set_property(TARGET SDL2_mixer PROPERTY INTERFACE_SDL2_SHARED 0)
endif()

# ---- libzip ----
# iOS does not provide the optional Annex K *_s functions. libzip's
# check_function_exists() probes can link false positives under the ld64.lld
# cross toolchain, so pin them off before FetchContent configures libzip.
set(HAVE_MEMCPY_S OFF CACHE INTERNAL "" FORCE)
set(HAVE_STRNCPY_S OFF CACHE INTERNAL "" FORCE)
set(HAVE_SNPRINTF_S OFF CACHE INTERNAL "" FORCE)
set(HAVE_STRERROR_S OFF CACHE INTERNAL "" FORCE)
set(HAVE_STRERRORLEN_S OFF CACHE INTERNAL "" FORCE)
set(HAVE_LOCALTIME_S OFF CACHE INTERNAL "" FORCE)
set(BUILD_SHARED_LIBS      OFF CACHE BOOL "" FORCE)
set(ENABLE_OPENSSL         OFF CACHE BOOL "" FORCE)
set(ENABLE_MBEDTLS         OFF CACHE BOOL "" FORCE)
set(ENABLE_WINDOWS_CRYPTO  OFF CACHE BOOL "" FORCE)
set(BUILD_REGRESS          OFF CACHE BOOL "" FORCE)
set(BUILD_EXAMPLES         OFF CACHE BOOL "" FORCE)
set(BUILD_DOC              OFF CACHE BOOL "" FORCE)
set(BUILD_TOOLS            OFF CACHE BOOL "" FORCE)
hypseus_fetchcontent_declare(libzip
    libzip-src
    https://github.com/nih-at/libzip/archive/refs/tags/v1.10.1.zip
)
FetchContent_MakeAvailable(libzip)

# Expose variables matching desktop pkg-config names used by src/CMakeLists.txt.
set(SDL2_INCLUDE_DIRS      "${sdl2_SOURCE_DIR}/include")
set(SDL2_TTF_INCLUDE_DIRS  "${sdl2_ttf_SOURCE_DIR}")
set(SDL2_IMAGE_INCLUDE_DIRS "${sdl2_image_SOURCE_DIR}/include")
set(SDL2_MIXER_INCLUDE_DIRS "${sdl2_mixer_SOURCE_DIR}/include")
set(SDL2_LIBRARIES         SDL2-static)
set(SDL2_TTF_LIBRARY       ${_HYPSEUS_SDL2_TTF_TARGET})
set(SDL2_IMAGE_LIBRARY     SDL2_image)
set(SDL2_MIXER_LIBRARY     SDL2_mixer)
set(OGG_INCLUDE_DIRS       ${libogg_SOURCE_DIR}/include)
set(OGG_LIBRARIES          ogg)
set(VORBIS_INCLUDE_DIRS    ${libvorbis_SOURCE_DIR}/include)
set(Vorbis_File_LIBRARY    vorbisfile)
set(Vorbis_Enc_LIBRARY     vorbisenc)
set(VORBISFILE_LIBRARIES   vorbisfile)
set(LIBZIP_LIBRARY         zip)
