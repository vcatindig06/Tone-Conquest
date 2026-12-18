cmake_minimum_required(VERSION 3.22)

project(ToneConquestEngine VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# NeuralAmpModelerCore is intentionally a compile-time stub for now. The
# checked-in source tree does not contain a verified NAM wrapper entry point,
# so enabling the option must never add a guessed source file or target_sources
# path. Keep the public switch for build-script compatibility, but force the
# engine-side feature macro off until the wrapper is integrated and tested.
option(TC_USE_NAM "Request NeuralAmpModelerCore integration (currently stubbed)" OFF)
if(TC_USE_NAM)
    message(STATUS "TC_USE_NAM requested; NAM remains stubbed until its wrapper entry point is verified")
endif()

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

# Fetch JUCE by hand so its module-source glob can be patched before it is
# added. JUCE finds module sources with file(GLOB_RECURSE ... CONFIGURE_DEPENDS),
# which leaves a stamp ninja reads as always stale on a cold build, so ninja
# re-runs CMake forever and stops with "manifest 'build.ninja' still dirty
# after 100 tries". Dropping CONFIGURE_DEPENDS removes that stamp.
FetchContent_GetProperties(JUCE)
if(NOT juce_POPULATED)
    FetchContent_Populate(JUCE)

    set(_juce_module_support "${juce_SOURCE_DIR}/extras/Build/CMake/JUCEModuleSupport.cmake")
    file(READ "${_juce_module_support}" _juce_module_support_contents)
    string(REPLACE "CONFIGURE_DEPENDS " "" _juce_module_support_contents "${_juce_module_support_contents}")
    file(WRITE "${_juce_module_support}" "${_juce_module_support_contents}")
endif()

add_subdirectory("${juce_SOURCE_DIR}" "${juce_BINARY_DIR}" EXCLUDE_FROM_ALL)

# The JUCE modules this engine uses. juce_audio_devices opens the audio device
# (Oboe on Android) and needs juce_events; Phase 2 adds the DSP graph on top.
set(TC_JUCE_MODULES
    juce_core
    juce_events
    juce_audio_basics
    juce_audio_devices
    juce_audio_formats
    juce_dsp)

# JUCE 9 has no juce_add_library(), so every target is a plain CMake library.
# Each JUCE module target carries its own source files in INTERFACE_SOURCES, so
# linking a module into a target compiles the module in that target. That is
# why the module link is PRIVATE: one target compiles JUCE, nothing else does.
function(tc_configure_engine target)
    target_include_directories(${target} PUBLIC include PRIVATE src)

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
    target_compile_definitions(${target} PRIVATE JUCE_USE_CURL=0 TC_USE_NAM=0)

    # Linux builds of juce_audio_devices include <alsa/asoundlib.h> and link
    # libasound. Neither is installed on the build machines, and no Linux
    # desktop release is planned, so the ALSA backend stays out of the build.
    # Android and Windows are not affected.
    if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
        target_compile_definitions(${target} PRIVATE JUCE_ALSA=0)
    endif()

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
        src/dsp/chain.cpp
        android/jni_bridge.cpp
        include/tc_api.h)

    tc_configure_engine(toneconquest)

    # JNI code needs the Android log library.
    target_link_libraries(toneconquest PRIVATE log)
else()
    add_library(tc_engine STATIC
        src/engine.cpp
        src/dsp/chain.cpp
        include/tc_api.h)

    tc_configure_engine(tc_engine)

    # Small host programs, so the engine can be proved on a desktop before a
    # phone is in reach. Not part of the Android build.
    add_executable(tc_smoke tests/smoke_test.cpp)
    target_link_libraries(tc_smoke PRIVATE tc_engine)

    # Renders the tone chain with no audio device, and checks the sound it makes.
    add_executable(tc_chain_test tests/chain_test.cpp)
    target_include_directories(tc_chain_test PRIVATE src)
    target_link_libraries(tc_chain_test PRIVATE tc_engine)

    # Focused checks for native audio blocks.
    add_executable(tc_routing_test tests/routing_test.cpp)
    target_include_directories(tc_routing_test PRIVATE src)
    target_link_libraries(tc_routing_test PRIVATE tc_engine)

    # Checks that grid rows route to Out 1 and Out 2.
    add_executable(tc_grid_routing_test tests/grid_routing_test.cpp)
    target_include_directories(tc_grid_routing_test PRIVATE src)
    target_link_libraries(tc_grid_routing_test PRIVATE tc_engine)
endif()
