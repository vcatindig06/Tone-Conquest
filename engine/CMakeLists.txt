cmake_minimum_required(VERSION 3.22)

project(ToneConquestEngine VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# NeuralAmpModelerCore is pinned to a reviewed upstream commit. Its loader
# entry point is NAM/get_dsp.cpp (nam::get_dsp), and its DSP headers are in NAM/.
option(TC_USE_NAM "Build the NeuralAmpModelerCore model backend" ON)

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

if(TC_USE_NAM)
    # Fetch the core without adding its desktop tools as a subproject. This
    # mirrors upstream's NAM source glob and initializes only the Eigen
    # submodule; nlohmann/json.hpp is committed in Dependencies/nlohmann.
    FetchContent_Declare(NAMCore
        GIT_REPOSITORY https://github.com/sdatkinson/NeuralAmpModelerCore.git
        GIT_TAG        98e6836298529c130241c3a54fc990a2c841f3ec
        GIT_SUBMODULES "Dependencies/eigen"
        GIT_SUBMODULES_RECURSE TRUE)

    FetchContent_GetProperties(NAMCore)
    if(NOT namcore_POPULATED)
        FetchContent_Populate(NAMCore)
    endif()

    # RTNeural is pinned to the commit used by AIDA-X. The STL backend avoids
    # the Eigen submodule and keeps the host and Android builds portable.
    set(RTNEURAL_STL ON CACHE BOOL "Use STL backend" FORCE)
    set(BUILD_TESTS OFF CACHE BOOL "Build RTNeural tests" FORCE)
    set(BUILD_BENCH OFF CACHE BOOL "Build RTNeural benchmarks" FORCE)
    set(BUILD_EXAMPLES OFF CACHE BOOL "Build RTNeural examples" FORCE)
    FetchContent_Declare(RTNeural
        GIT_REPOSITORY https://github.com/jatinchowdhury18/RTNeural.git
        GIT_TAG        0169432522392ed2c747511a3b65c603700189af)
    FetchContent_GetProperties(RTNeural)
    if(NOT rtneural_POPULATED)
        FetchContent_Populate(RTNeural)
    endif()
    if(NOT EXISTS "${rtneural_SOURCE_DIR}/RTNeural/RTNeural.h"
       OR NOT EXISTS "${rtneural_SOURCE_DIR}/modules/json/json.hpp")
        message(FATAL_ERROR "RTNeural source or its JSON dependency is incomplete")
    endif()

    file(GLOB TC_NAM_SOURCES
        "${namcore_SOURCE_DIR}/NAM/*.cpp"
        "${namcore_SOURCE_DIR}/NAM/*.c"
        "${namcore_SOURCE_DIR}/NAM/*/*.cpp"
        "${namcore_SOURCE_DIR}/NAM/*/*/*.cpp")

    list(FIND TC_NAM_SOURCES "${namcore_SOURCE_DIR}/NAM/get_dsp.cpp" TC_NAM_LOADER_SOURCE_INDEX)
    if(TC_NAM_LOADER_SOURCE_INDEX EQUAL -1)
        message(FATAL_ERROR
            "TC_USE_NAM=ON but the pinned tree is missing NAM/get_dsp.cpp, the verified nam::get_dsp entry point")
    endif()

    if(NOT EXISTS "${namcore_SOURCE_DIR}/NAM/dsp.h"
       OR NOT EXISTS "${namcore_SOURCE_DIR}/Dependencies/eigen/Eigen/Dense"
       OR NOT EXISTS "${namcore_SOURCE_DIR}/Dependencies/nlohmann/json.hpp")
        message(FATAL_ERROR "NeuralAmpModelerCore source or required Eigen/JSON dependency is incomplete")
    endif()

    if(NOT ANDROID)
        # Keep NAM's static parser registrations alive for host tests. A shared
        # core library ensures each architecture registration unit is loaded.
        add_library(tc_nam_core SHARED ${TC_NAM_SOURCES})
        target_include_directories(tc_nam_core SYSTEM PUBLIC
            "${namcore_SOURCE_DIR}/NAM"
            "${namcore_SOURCE_DIR}/Dependencies/eigen"
            "${namcore_SOURCE_DIR}/Dependencies/nlohmann")
        target_compile_definitions(tc_nam_core PRIVATE NAM_SAMPLE_FLOAT NAM_ENABLE_A2_FAST)
        set_target_properties(tc_nam_core PROPERTIES POSITION_INDEPENDENT_CODE ON)
    endif()
endif()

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
    target_compile_definitions(${target} PRIVATE JUCE_USE_CURL=0)

    if(TC_USE_NAM)
        target_sources(${target} PRIVATE
            src/nam/nam_model.cpp
            src/nam/nam_amp.cpp
            src/nam/aida_model.cpp)
        target_include_directories(${target} SYSTEM PRIVATE
            "${rtneural_SOURCE_DIR}")
        target_compile_definitions(${target} PRIVATE RTNEURAL_USE_STL=1 RTNEURAL_DEFAULT_ALIGNMENT=16)
        target_include_directories(${target} SYSTEM PRIVATE
            "${namcore_SOURCE_DIR}/NAM"
            "${namcore_SOURCE_DIR}/Dependencies/eigen"
            "${namcore_SOURCE_DIR}/Dependencies/nlohmann")
        target_compile_definitions(${target} PRIVATE TC_USE_NAM=1 NAM_SAMPLE_FLOAT NAM_ENABLE_A2_FAST)

        if(ANDROID)
            # Android ships one JNI library, so include the verified NAM source
            # set in that shared target instead of introducing another .so.
            target_sources(${target} PRIVATE ${TC_NAM_SOURCES})
        else()
            target_link_libraries(${target} PRIVATE tc_nam_core)
        endif()
    else()
        target_compile_definitions(${target} PRIVATE TC_USE_NAM=0)
    endif()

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

    # Long-session stability, CPU, processing time, peaks, and rig changes.
    add_executable(tc_stability_test tests/stability_test.cpp)
    target_include_directories(tc_stability_test PRIVATE src)
    target_link_libraries(tc_stability_test PRIVATE tc_engine)

    # Amp blocks and built-in cab blocks: every control and cab response.
    add_executable(tc_amp_cab_test tests/amp_cab_test.cpp)
    target_include_directories(tc_amp_cab_test PRIVATE src)
    target_link_libraries(tc_amp_cab_test PRIVATE tc_engine)

    # Drive pedals: every control changes the sound, output controls raise level.
    add_executable(tc_drive_test tests/drive_test.cpp)
    target_include_directories(tc_drive_test PRIVATE src)
    target_link_libraries(tc_drive_test PRIVATE tc_engine)

    # Compressor and gate pedals: every control changes the sound.
    add_executable(tc_dynamics_test tests/dynamics_test.cpp)
    target_include_directories(tc_dynamics_test PRIVATE src)
    target_link_libraries(tc_dynamics_test PRIVATE tc_engine)

    # EQ pedals: every control changes the sound, output controls raise level.
    add_executable(tc_eq_test tests/eq_test.cpp)
    target_include_directories(tc_eq_test PRIVATE src)
    target_link_libraries(tc_eq_test PRIVATE tc_engine)

    # Reverb pedals: every control changes the sound.
    add_executable(tc_reverb_test tests/reverb_test.cpp)
    target_include_directories(tc_reverb_test PRIVATE src)
    target_link_libraries(tc_reverb_test PRIVATE tc_engine)

    # Delay pedals: every control changes the sound.
    add_executable(tc_delay_test tests/delay_test.cpp)
    target_include_directories(tc_delay_test PRIVATE src)
    target_link_libraries(tc_delay_test PRIVATE tc_engine)

    # Delay and reverb tails keep ringing after the block is switched off.
    add_executable(tc_trails_test tests/trails_test.cpp)
    target_include_directories(tc_trails_test PRIVATE src)
    target_link_libraries(tc_trails_test PRIVATE tc_engine)

    # Modulation pedals: every control changes the sound.
    add_executable(tc_modulation_test tests/modulation_test.cpp)
    target_include_directories(tc_modulation_test PRIVATE src)
    target_link_libraries(tc_modulation_test PRIVATE tc_engine)

    add_executable(tc_pitch_test tests/pitch_test.cpp)
    target_include_directories(tc_pitch_test PRIVATE src)
    target_link_libraries(tc_pitch_test PRIVATE tc_engine)

    # Focused checks for native audio blocks.
    add_executable(tc_routing_test tests/routing_test.cpp)
    target_include_directories(tc_routing_test PRIVATE src)
    target_link_libraries(tc_routing_test PRIVATE tc_engine)

    # Loopback latency probe math with no audio device needed.
    add_executable(tc_loopback_test tests/loopback_test.cpp)
    target_include_directories(tc_loopback_test PRIVATE src)

    # Repeatable round-trip latency measurement on a real audio interface.
    add_executable(tc_loopback_check ../tools/loopback_check.cpp)
    target_include_directories(tc_loopback_check PRIVATE src)
    target_link_libraries(tc_loopback_check PRIVATE tc_engine)

    # Standalone signal-analysis and output-click checks for the Tools screen.
    add_executable(tc_tools_test tests/tools_test.cpp)
    target_include_directories(tc_tools_test PRIVATE src)
    target_link_libraries(tc_tools_test PRIVATE tc_engine)

    # USB audio device selection rules. No audio device or JUCE needed.
    add_executable(tc_audio_device_test tests/audio_device_select_test.cpp)
    target_include_directories(tc_audio_device_test PRIVATE src)

    # WAV impulse response loader, cab block swap and atom-free path queue.
    add_executable(tc_ir_test tests/ir_loader_test.cpp)
    target_include_directories(tc_ir_test PRIVATE src include)
    target_link_libraries(tc_ir_test PRIVATE tc_engine)

    # Lock-free audio work queue, worker recording and level meter.
    add_executable(tc_work_queue_test tests/work_queue_test.cpp)
    target_include_directories(tc_work_queue_test PRIVATE src)
    target_link_libraries(tc_work_queue_test PRIVATE tc_engine)

    add_executable(tc_backing_track_test tests/backing_track_test.cpp)
    target_include_directories(tc_backing_track_test PRIVATE src include)
    target_link_libraries(tc_backing_track_test PRIVATE tc_engine)

    if(TC_USE_NAM)
        add_executable(tc_nam_test tests/nam_backend_test.cpp)
        target_include_directories(tc_nam_test PRIVATE src)
        target_link_libraries(tc_nam_test PRIVATE tc_engine)

        add_executable(tc_aida_model_test tests/aida_model_test.cpp)
        target_include_directories(tc_aida_model_test PRIVATE src)
        target_link_libraries(tc_aida_model_test PRIVATE tc_engine)
    endif()
endif()
