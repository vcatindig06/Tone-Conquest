cmake_minimum_required(VERSION 3.22)

project(ToneConquestEngine VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# JUCE 9 is the audio framework. It is AGPLv3 or commercial; release 1 uses the
# free Starter tier. The version tag is pinned so every machine builds the same code.
#
# JUCE builds its helper binary (juceaide) during configuration. That binary
# needs the FreeType headers, which this machine does not have, and it only
# writes idata, icon and plist files that this engine does not use.
#
# Two options control it, and both must be set before JUCE is added:
#   JUCE_MODULES_ONLY=ON  configures the JUCE modules and stops. It never adds
#                         extras/Build, so juceaide is never configured.
#   JUCE_BUILD_HELPER_TOOLS=OFF  states the intent. On its own it is not enough
#                         in JUCE 9: that path still re-invokes cmake with
#                         -DJUCE_BUILD_HELPER_TOOLS=ON to bootstrap the tool.
set(JUCE_MODULES_ONLY ON CACHE BOOL "Configure the JUCE modules only" FORCE)
set(JUCE_BUILD_HELPER_TOOLS OFF CACHE BOOL "Build JUCE's juceaide helper tool" FORCE)

include(FetchContent)
FetchContent_Declare(JUCE
    GIT_REPOSITORY https://github.com/juce-framework/JUCE.git
    GIT_TAG        9.0.7
    GIT_SHALLOW    TRUE)
FetchContent_MakeAvailable(JUCE)

# The JUCE modules this engine uses. Phase 1 adds juce_audio_devices (Oboe on
# Android); Phase 2 adds the DSP graph on top of these.
set(TC_JUCE_MODULES
    juce_core
    juce_audio_basics
    juce_audio_formats
    juce_dsp)

# JUCE 9 has no juce_add_library(), so every target is a plain CMake library.
# Each JUCE module target carries its own source files in INTERFACE_SOURCES, so
# linking a module into a target compiles the module in that target. That is
# why the module link is PRIVATE: one target compiles JUCE, nothing else does.
function(tc_configure_engine target)
    target_include_directories(${target} PUBLIC include)

    foreach(module IN LISTS TC_JUCE_MODULES)
        if(NOT TARGET ${module})
            message(FATAL_ERROR "JUCE module target '${module}' is not available")
        endif()

        target_link_libraries(${target} PRIVATE ${module})
    endforeach()

    # JUCE_MODULES_ONLY also skips JUCE's package lookups, so nothing finds
    # libcurl headers. The engine does no networking, so juce_core is told to
    # leave libcurl out. This must be PRIVATE: the definition is only needed
    # where the JUCE sources are compiled.
    target_compile_definitions(${target} PRIVATE JUCE_USE_CURL=0)

    # JUCE_MODULES_ONLY skips JUCE's own helper targets, so the recommended-flag
    # targets (juce::juce_recommended_*) do not exist. Set the warnings here.
    if(MSVC)
        target_compile_options(${target} PRIVATE /W4)
    else()
        target_compile_options(${target} PRIVATE -Wall -Wextra)
    endif()

    set_target_properties(${target} PROPERTIES
        POSITION_INDEPENDENT_CODE ON
        CXX_VISIBILITY_PRESET hidden)
endfunction()

if(ANDROID)
    # The app loads this one library. It holds the engine and the JNI bridge;
    # Gradle packages it as libtoneconquest.so inside the APK.
    add_library(toneconquest SHARED
        src/engine.cpp
        android/jni_bridge.cpp
        include/tc_api.h)

    tc_configure_engine(toneconquest)

    # JNI code needs the Android log library.
    target_link_libraries(toneconquest PRIVATE log)
else()
    add_library(tc_engine STATIC
        src/engine.cpp
        include/tc_api.h)

    tc_configure_engine(tc_engine)

    # A small host program, so the engine can be proved on a desktop before a
    # phone is in reach. Not part of the Android build.
    add_executable(tc_smoke tests/smoke_test.cpp)
    target_link_libraries(tc_smoke PRIVATE tc_engine)
endif()
