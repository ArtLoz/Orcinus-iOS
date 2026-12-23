cmake_minimum_required(VERSION 3.24)

# OrcaSlicer's libslic3r engine and its upstream Catch2 test suites for iOS,
# with libvgcode and the app's facade over the engine, shared with the Android
# version, and the facade's suite.
#
# This file is the iOS counterpart of upstream's top-level CMakeLists.txt:
# global compile settings and package discovery are mirrored from it, while the
# libslic3r source list is read from upstream at configure time. Dependencies
# come from the prefix produced by engine/deps.

project(OrcinusEngine LANGUAGES C CXX OBJCXX)

if(NOT CMAKE_SYSTEM_NAME STREQUAL "iOS")
    message(FATAL_ERROR "Configure with the ios-simulator or ios-device preset")
endif()

get_filename_component(ORCA_UPSTREAM_DIR "${CMAKE_CURRENT_LIST_DIR}/../upstream/OrcaSlicer" ABSOLUTE)
set(LIBDIR "${ORCA_UPSTREAM_DIR}/src")
set(LIBDIR_BIN "${CMAKE_CURRENT_BINARY_DIR}/src")
# The code shared with the Android version, with its paths: the engine facade
# and its suites, the toolpaths file format, the libvgcode OpenGL ES patch.
# upstream/android holds it at the commit of upstream/android.lock.json; a
# checkout of the Android version can stand in to try a newer one.
get_filename_component(ORCINUS_ANDROID_DEFAULT_DIR "${CMAKE_CURRENT_LIST_DIR}/../upstream/android" ABSOLUTE)
set(ORCINUS_ANDROID_DIR "${ORCINUS_ANDROID_DEFAULT_DIR}" CACHE PATH "The code shared with the Android version, in its layout")

option(ENGINE_BUILD_TESTS "Build OrcaSlicer's libslic3r and fff_print suites and the facade's" ON)

list(APPEND CMAKE_MODULE_PATH "${ORCA_UPSTREAM_DIR}/cmake/modules" "${CMAKE_CURRENT_LIST_DIR}/cmake")
include("${ORCA_UPSTREAM_DIR}/version.inc")
include(OrcaSourceLists)

# ---------------------------------------------------------------------------
# Compile settings mirrored from upstream CMakeLists.txt (GCC/Clang branches).
# ---------------------------------------------------------------------------
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(SLIC3R_STATIC ON)
set(IS_CROSS_COMPILE TRUE)

add_compile_definitions("BBL_RELEASE_TO_PUBLIC=$<CONFIG:Release>")
add_compile_options(-fsigned-char)
add_compile_definitions("$<IF:$<CONFIG:Debug>,DEBUG,NDEBUG>")
string(APPEND CMAKE_CXX_FLAGS " -Wall -Wno-reorder")
add_compile_options(
    -Werror=return-type
    -Wno-unused-function
    -Wno-unused-variable
    -Wno-unused-but-set-variable
    -Wno-unused-label
    -Wno-unused-local-typedefs
    -Wno-sign-compare
    -Wno-misleading-indentation
    -Wno-switch
    -Wno-ignored-attributes
    -Wno-deprecated-declarations
)
# As upstream's CMakeLists.txt: only where the compiler knows the warning. Apple
# clang 21 (Xcode 27) does not, and Clipper2 builds with -Werror.
include(CheckCXXCompilerFlag)
check_cxx_compiler_flag(-Wno-error=enum-constexpr-conversion HAS_WNO_ERROR_ENUM_CONSTEXPR_CONV)
if(HAS_WNO_ERROR_ENUM_CONSTEXPR_CONV)
    add_compile_options(-Wno-error=enum-constexpr-conversion)
endif()
include_directories(SYSTEM "${LIBDIR}")
add_definitions(-DwxUSE_UNICODE -D_UNICODE -DUNICODE -DWXINTL_NO_GETTEXT_MACRO -DwxNO_UNSAFE_WXSTRING_CONV)

# Upstream reads the short hash from git; the pinned commit is recorded in the lock file.
file(READ "${CMAKE_CURRENT_LIST_DIR}/../upstream/orca.lock.json" orca_lock)
string(JSON orca_commit GET "${orca_lock}" commit)
string(SUBSTRING "${orca_commit}" 0 7 GIT_COMMIT_HASH)
add_definitions("-DGIT_COMMIT_HASH=\"${GIT_COMMIT_HASH}\"")

function(slic3r_remap_configs targets from_Cfg to_Cfg)
    # Only needed by multi-configuration MSVC builds upstream.
endfunction()

# ---------------------------------------------------------------------------
# Packages, as found by upstream CMakeLists.txt.
# ---------------------------------------------------------------------------
if(POLICY CMP0167)
    cmake_policy(SET CMP0167 NEW)
endif()
# As upstream on Apple: libpng installs png.framework, a dynamic one, beside its
# static library. A simulator loads it from this Mac's disk; a device has none.
set(CMAKE_FIND_FRAMEWORK LAST)
set(Boost_USE_STATIC_LIBS ON)
find_package(Boost 1.83.0 REQUIRED COMPONENTS system filesystem thread log log_setup locale regex chrono atomic date_time iostreams program_options nowide)
find_package(Eigen3 5.0.1 REQUIRED)

add_library(boost_libs INTERFACE)
add_library(boost_headeronly INTERFACE)
target_include_directories(boost_headeronly SYSTEM INTERFACE ${Boost_INCLUDE_DIRS})
target_link_libraries(boost_libs INTERFACE boost_headeronly ${Boost_LIBRARIES})

set(TBB_STATIC 1)
find_package(TBB REQUIRED)
find_package(OpenSSL REQUIRED)
find_package(ZLIB REQUIRED)
find_package(EXPAT 2.10.0 REQUIRED)
find_package(PNG REQUIRED)
find_package(cereal REQUIRED)
if(NOT TARGET cereal::cereal)
    set_target_properties(cereal PROPERTIES IMPORTED_GLOBAL TRUE)
    add_library(cereal::cereal ALIAS cereal)
else()
    set_target_properties(cereal::cereal PROPERTIES IMPORTED_GLOBAL TRUE)
endif()
find_package(NLopt 1.4 REQUIRED)
find_package(libnoise REQUIRED)

set(CGAL_DO_NOT_WARN_ABOUT_CMAKE_BUILD_TYPE ON CACHE BOOL "" FORCE)
# As in upstream libslic3r: CGAL's config resets policies, so its Boost lookup
# takes CMP0167 from the default.
set(CMAKE_POLICY_DEFAULT_CMP0167 NEW)
find_package(CGAL 6.2 REQUIRED)
find_package(assimp REQUIRED)
unset(CMAKE_POLICY_DEFAULT_CMP0167)
find_package(JPEG REQUIRED)
# draco installs its config as "draco"; on case-sensitive hosts upstream's
# "Draco" request resolves through the same file.
find_package(draco REQUIRED CONFIG)
# OCCT installs its package in lib/cmake/occt, which a search by the package
# name does not reach; upstream libslic3r points at it the same way.
foreach(prefix IN LISTS CMAKE_PREFIX_PATH)
    if(NOT OpenCASCADE_DIR AND EXISTS "${prefix}/lib/cmake/occt/OpenCASCADEConfig.cmake")
        set(OpenCASCADE_DIR "${prefix}/lib/cmake/occt")
    endif()
endforeach()
find_package(OpenCASCADE REQUIRED)
find_package(OpenCV REQUIRED core)

# Upstream's own bundled libraries. Only targets that libslic3r and the tests
# link are built; GUI-only entries such as imgui and hidapi stay unused.
add_subdirectory("${ORCA_UPSTREAM_DIR}/deps_src" "${CMAKE_CURRENT_BINARY_DIR}/deps_src" EXCLUDE_FROM_ALL)

# ---------------------------------------------------------------------------
# libslic3r: upstream source list, its Apple additions, minus iOS exclusions.
# ---------------------------------------------------------------------------
set(LIBSLIC3R_DIR "${LIBDIR}/libslic3r")
set(LIBSLIC3R_CMAKE "${LIBSLIC3R_DIR}/CMakeLists.txt")

orca_read_cmake_list("${LIBSLIC3R_CMAKE}" "set\\(lisbslic3r_sources" libslic3r_sources)
# Upstream adds these on every Apple platform, iOS included: MacUtils.mm
# (Foundation) and Format/ModelIO.mm, which converts USD, ABC, and PLY files
# with Apple's ModelIO.
orca_read_cmake_list("${LIBSLIC3R_CMAKE}" "if \\(APPLE\\)[ \t\r\n]+list\\(APPEND lisbslic3r_sources" libslic3r_apple_sources)
list(APPEND libslic3r_sources ${libslic3r_apple_sources})
orca_exclude_sources(
    libslic3r_sources
    # SLA hollowing requires OpenVDB; SLA printing is outside the iOS scope.
    SLA/Hollowing.cpp
)
list(TRANSFORM libslic3r_sources PREPEND "${LIBSLIC3R_DIR}/")

# Fixes OrcaSlicer made after the submodule's version, each a patch over one
# libslic3r source: the Android version's engine/patches/libslic3r-*.patch,
# paths relative to src/libslic3r. As in its engine/CMakeLists.txt
# (orca_patch_libslic3r_source), the file is copied into the build tree with
# LF line endings, patched there and compiled instead of the upstream one; its
# includes still resolve through LIBSLIC3R_DIR. The copy is redone whenever
# the upstream file or the patch changes, and a patch that no longer applies
# stops the configure: OrcaSlicer has the fix, and the patch goes. Android
# names each patch's file in its CMake; here the file comes from the patch's
# own header, so a patch the Android version adds or drops needs no change.
find_package(Git REQUIRED)
set(LIBSLIC3R_PATCHED_DIR "${CMAKE_CURRENT_BINARY_DIR}/libslic3r-patched")
# Replaces `source` of the list `sources`, a file of `directory`, by its copy in
# `patched_directory` with the patch applied.
function(orca_patch_source sources directory patched_directory source patch)
    set(upstream "${directory}/${source}")
    set(patched "${patched_directory}/${source}")
    get_filename_component(patch_name "${patch}" NAME)
    file(READ "${upstream}" content)
    string(REPLACE "\r\n" "\n" content "${content}")
    file(READ "${patch}" patch_text)
    string(REPLACE "\r\n" "\n" patch_text "${patch_text}")
    string(SHA256 stamp "${content}${patch_text}")
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${upstream}" "${patch}")
    set(stamp_file "${patched}.stamp")
    set(previous_stamp "")
    if(EXISTS "${stamp_file}")
        file(READ "${stamp_file}" previous_stamp)
    endif()
    if(NOT previous_stamp STREQUAL stamp)
        file(WRITE "${patched}" "${content}")
        file(WRITE "${patched_directory}/${patch_name}" "${patch_text}")
        # The ceiling keeps git from treating the copy as part of this repository.
        execute_process(
            COMMAND "${CMAKE_COMMAND}" -E env "GIT_CEILING_DIRECTORIES=${CMAKE_CURRENT_BINARY_DIR}"
                "${GIT_EXECUTABLE}" apply --verbose "${patched_directory}/${patch_name}"
            WORKING_DIRECTORY "${patched_directory}"
            RESULT_VARIABLE patch_result
        )
        if(NOT patch_result EQUAL 0)
            message(FATAL_ERROR "${patch} does not apply to ${upstream}; remove it if OrcaSlicer already has the fix")
        endif()
        file(WRITE "${stamp_file}" "${stamp}")
    endif()
    list(FIND ${sources} "${upstream}" index)
    if(index EQUAL -1)
        message(FATAL_ERROR "${patch}: ${source} is no longer one of ${sources}")
    endif()
    list(REMOVE_AT ${sources} ${index})
    list(INSERT ${sources} ${index} "${patched}")
    set(${sources} "${${sources}}" PARENT_SCOPE)
endfunction()
file(GLOB libslic3r_patches "${ORCINUS_ANDROID_DIR}/engine/patches/libslic3r-*.patch")
list(SORT libslic3r_patches)
# This version's own ones, for what a project cannot do without them.
file(GLOB libslic3r_ios_patches "${CMAKE_CURRENT_LIST_DIR}/patches/libslic3r-*.patch")
list(SORT libslic3r_ios_patches)
list(APPEND libslic3r_patches ${libslic3r_ios_patches})
macro(orca_apply_patches patches sources directory patched_directory)
    foreach(patch IN LISTS ${patches})
        file(STRINGS "${patch}" patch_targets REGEX "^\\+\\+\\+ b/")
        list(LENGTH patch_targets patch_target_count)
        if(NOT patch_target_count EQUAL 1)
            message(FATAL_ERROR "${patch} must change exactly one source")
        endif()
        string(REGEX REPLACE "^\\+\\+\\+ b/([^\t]+).*$" "\\1" patch_source "${patch_targets}")
        orca_patch_source(${sources} "${directory}" "${patched_directory}" "${patch_source}" "${patch}")
    endforeach()
endmacro()
orca_apply_patches(libslic3r_patches libslic3r_sources "${LIBSLIC3R_DIR}" "${LIBSLIC3R_PATCHED_DIR}")

orca_read_cmake_list("${LIBSLIC3R_CMAKE}" "add_library\\(libslic3r_cgal STATIC" libslic3r_cgal_sources)
list(TRANSFORM libslic3r_cgal_sources PREPEND "${LIBSLIC3R_DIR}/")

orca_read_cmake_list("${LIBSLIC3R_CMAKE}" "set\\(OCCT_LIBS" OCCT_LIBS)

if(NOT DEFINED ORCA_CHECK_GCODE_PLACEHOLDERS)
    set(ORCA_CHECK_GCODE_PLACEHOLDERS "0")
endif()
set(LIBSLIC3R_GENERATED_DIR "${CMAKE_CURRENT_BINARY_DIR}/libslic3r")
configure_file("${LIBSLIC3R_DIR}/libslic3r_version.h.in" "${LIBSLIC3R_GENERATED_DIR}/libslic3r_version.h" @ONLY)

add_library(libslic3r STATIC ${libslic3r_sources} "${LIBSLIC3R_GENERATED_DIR}/libslic3r_version.h")

add_library(libslic3r_cgal STATIC ${libslic3r_cgal_sources})
target_include_directories(libslic3r_cgal PRIVATE "${LIBSLIC3R_GENERATED_DIR}")
# Lets CGAL algorithms given CGAL::Parallel_if_available_tag run on TBB.
target_compile_definitions(libslic3r_cgal PRIVATE CGAL_LINKED_WITH_TBB)
target_link_libraries(libslic3r_cgal PRIVATE CGAL::CGAL admesh libigl mcut boost_libs TBB::tbb)

target_compile_definitions(libslic3r PUBLIC -DUSE_TBB -DTBB_USE_CAPTURED_EXCEPTION=0)
# CGAL changes Kd_tree's member layout when TBB is enabled; every consumer
# matches libslic3r_cgal, as upstream does.
target_compile_definitions(libslic3r PUBLIC CGAL_LINKED_WITH_TBB)
target_include_directories(libslic3r PRIVATE "${LIBSLIC3R_DIR}" "${LIBSLIC3R_DIR}/TextureToColor" PUBLIC "${LIBSLIC3R_GENERATED_DIR}")
target_include_directories(libslic3r SYSTEM PUBLIC ${EXPAT_INCLUDE_DIRS} ${OpenCASCADE_INCLUDE_DIR})
# The iOS SDK has no <libproc.h>, which utils.cpp includes on Apple platforms;
# engine/compat/ios provides the one function it uses.
target_include_directories(libslic3r PRIVATE "${CMAKE_CURRENT_LIST_DIR}/compat/ios")

# Same link interface as upstream.
find_library(FOUNDATION Foundation REQUIRED)
find_library(MODELIO ModelIO REQUIRED)
target_link_libraries(
    libslic3r
    PUBLIC
        Eigen3::Eigen
        admesh
        libigl
        libnest2d
        miniz
        opencv_world
        assimp::assimp
    PRIVATE
        ${CMAKE_DL_LIBS}
        ${EXPAT_LIBRARIES}
        ${OCCT_LIBS}
        boost_libs
        cereal::cereal
        Clipper2
        draco::draco
        glu-libtess
        JPEG::JPEG
        libslic3r_cgal
        mcut
        noise::noise
        PNG::PNG
        qhull
        qoi
        semver
        TBB::tbb
        TBB::tbbmalloc
        ZLIB::ZLIB
        OpenSSL::Crypto
        ${FOUNDATION}
        ${MODELIO}
)

# Upstream force-includes pchheader.hpp into every libslic3r translation unit;
# the Objective-C++ files are left out of it.
target_precompile_headers(libslic3r PRIVATE "${LIBSLIC3R_DIR}/pchheader.hpp")
foreach(source IN LISTS libslic3r_sources)
    if(source MATCHES "\\.mm$")
        set_source_files_properties("${source}" PROPERTIES SKIP_PRECOMPILE_HEADERS ON)
    endif()
endforeach()

# ---------------------------------------------------------------------------
# libvgcode: OrcaSlicer's G-code viewer, in its OpenGL ES variant. The engine
# converts toolpaths for it (libvgcode::convert), and the app draws them with it.
#
# OrcaSlicer never builds that variant, and it does not compile upstream, so,
# as in the Android version, the sources are copied into the build tree and
# patched there: first with the Android version's engine/patches/
# libvgcode-opengl-es.patch, then with patches/libvgcode-ios-gles-loader.patch,
# which loads OpenGL ES on iOS (see README.md), patches/libvgcode-ios-light-
# segments.patch, which turns a large print whole, patches/libvgcode-ios-
# memory.patch, which fits it into a tablet's memory, and patches/libvgcode-ios-
# large-prints.patch, which shows and turns one of millions of lines. The copy is
# redone whenever the upstream sources or a patch change.
# ---------------------------------------------------------------------------
set(LIBVGCODE_UPSTREAM_DIR "${LIBDIR}/libvgcode")
set(LIBVGCODE_PATCHES
    "${ORCINUS_ANDROID_DIR}/engine/patches/libvgcode-opengl-es.patch"
    "${CMAKE_CURRENT_LIST_DIR}/patches/libvgcode-ios-gles-loader.patch"
    "${CMAKE_CURRENT_LIST_DIR}/patches/libvgcode-ios-light-segments.patch"
    "${CMAKE_CURRENT_LIST_DIR}/patches/libvgcode-ios-memory.patch"
    "${CMAKE_CURRENT_LIST_DIR}/patches/libvgcode-ios-large-prints.patch"
)
# As the Android version's engine/CMakeLists.txt: the copy sits in a directory
# named libvgcode, so "libvgcode/include/..." from LIBVGCODE_PATCHED_ROOT sees
# the patched API.
set(LIBVGCODE_PATCHED_ROOT "${CMAKE_CURRENT_BINARY_DIR}/libvgcode-patched")
set(LIBVGCODE_SOURCE_DIR "${LIBVGCODE_PATCHED_ROOT}/libvgcode")
file(GLOB_RECURSE libvgcode_upstream_files LIST_DIRECTORIES false RELATIVE "${LIBVGCODE_UPSTREAM_DIR}" "${LIBVGCODE_UPSTREAM_DIR}/*")
list(SORT libvgcode_upstream_files)
set(libvgcode_inputs "")
foreach(file IN LISTS libvgcode_upstream_files)
    file(SHA256 "${LIBVGCODE_UPSTREAM_DIR}/${file}" file_hash)
    string(APPEND libvgcode_inputs "${file} ${file_hash}\n")
endforeach()
foreach(patch IN LISTS LIBVGCODE_PATCHES)
    file(SHA256 "${patch}" patch_hash)
    string(APPEND libvgcode_inputs "${patch} ${patch_hash}\n")
endforeach()
string(SHA256 libvgcode_stamp "${libvgcode_inputs}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS ${LIBVGCODE_PATCHES})
set(libvgcode_stamp_file "${LIBVGCODE_PATCHED_ROOT}.stamp")
set(libvgcode_previous_stamp "")
if(EXISTS "${libvgcode_stamp_file}")
    file(READ "${libvgcode_stamp_file}" libvgcode_previous_stamp)
endif()
if(NOT libvgcode_previous_stamp STREQUAL libvgcode_stamp)
    file(REMOVE_RECURSE "${LIBVGCODE_SOURCE_DIR}")
    file(COPY "${LIBVGCODE_UPSTREAM_DIR}/" DESTINATION "${LIBVGCODE_SOURCE_DIR}")
    foreach(patch IN LISTS LIBVGCODE_PATCHES)
        # The ceiling keeps git from treating the copy as part of this repository.
        execute_process(
            COMMAND "${CMAKE_COMMAND}" -E env "GIT_CEILING_DIRECTORIES=${CMAKE_CURRENT_BINARY_DIR}"
                "${GIT_EXECUTABLE}" apply --verbose "${patch}"
            WORKING_DIRECTORY "${LIBVGCODE_SOURCE_DIR}"
            RESULT_VARIABLE libvgcode_patch_result
        )
        if(NOT libvgcode_patch_result EQUAL 0)
            message(FATAL_ERROR "${patch} does not apply to ${LIBVGCODE_UPSTREAM_DIR}")
        endif()
    endforeach()
    file(WRITE "${libvgcode_stamp_file}" "${libvgcode_stamp}")
endif()
set(SLIC3R_OPENGL_ES ON)
add_subdirectory("${LIBVGCODE_SOURCE_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/libvgcode" EXCLUDE_FROM_ALL)
# glad's GLES loader compiles against EGL's header, which iOS lacks; compat/ios
# provides the one declaration it needs. The functions themselves come from
# OpenGLES.framework, which the app links.
target_compile_definitions(libvgcode PRIVATE GLAD_GLES2_USE_SYSTEM_EGL=1)
target_include_directories(libvgcode PRIVATE "${CMAKE_CURRENT_LIST_DIR}/compat/ios")

# ---------------------------------------------------------------------------
# The app's facade over the engine, shared with the Android version:
# orca_engine_adapter (orca_engine_adapter.hpp is the stable C++ boundary;
# OrcaSlicer's types stay behind it) and its integration suite. Sources and
# their list are the Android version's (slicing/native/src/main/cpp); the JNI
# bridge is left out, and the logcat sink is replaced with an os_log one.
# ---------------------------------------------------------------------------
set(ADAPTER_DIR "${ORCINUS_ANDROID_DIR}/slicing/native/src/main/cpp")
set(TOOLPATHS_DIR "${ORCINUS_ANDROID_DIR}/render/gcode/src/main/cpp")
set(ADAPTER_TESTS_DIR "${ORCINUS_ANDROID_DIR}/slicing/native/src/test/cpp")

orca_read_cmake_list("${ADAPTER_DIR}/CMakeLists.txt" "add_library\\(orca_engine_adapter STATIC" adapter_sources)
orca_exclude_sources(adapter_sources android_log_sink.cpp)
list(TRANSFORM adapter_sources PREPEND "${ADAPTER_DIR}/" REGEX "^[^/]")
# This version's fixes of the facade, applied to copies as libslic3r's are.
file(GLOB adapter_patches "${CMAKE_CURRENT_LIST_DIR}/patches/adapter-*.patch")
list(SORT adapter_patches)
orca_apply_patches(adapter_patches adapter_sources "${ADAPTER_DIR}" "${CMAKE_CURRENT_BINARY_DIR}/adapter-patched")

# The toolpaths file format, shared by the engine, which writes it, and the viewer.
add_library(orcinus_toolpaths_file INTERFACE)
target_include_directories(orcinus_toolpaths_file INTERFACE "${TOOLPATHS_DIR}" "${LIBDIR}")

add_library(
    orca_engine_adapter STATIC
    ${adapter_sources}
    "${CMAKE_CURRENT_LIST_DIR}/adapter/os_log_sink.cpp"
    "${CMAKE_CURRENT_LIST_DIR}/adapter/release_memory.cpp"
)
target_include_directories(orca_engine_adapter PUBLIC "${ADAPTER_DIR}" "${CMAKE_CURRENT_LIST_DIR}/adapter")
# LibVGCodeWrapper.hpp includes libvgcode relative to src/slic3r, and
# slic3r/GUI/GUI_Preview.hpp, a wxWidgets panel it does not use: its include
# guard is defined so the header is skipped.
target_include_directories(orca_engine_adapter PRIVATE "${LIBDIR}/slic3r")
target_compile_definitions(orca_engine_adapter PRIVATE slic3r_GUI_Preview_hpp_)
target_link_libraries(
    orca_engine_adapter
    PUBLIC libslic3r
    PRIVATE boost_libs CGAL::CGAL nanosvg PNG::PNG libvgcode orcinus_toolpaths_file TBB::tbb TBB::tbbmalloc
)

# ---------------------------------------------------------------------------
# The 3D view's native helpers, shared with the Android version
# (render/scene/src/main/cpp): the tree that finds the triangles a ray meets on
# a large mesh, and the convex hull a large mesh is measured by. The JNI bridge
# and the Android build are left out; Swift calls them through the framework.
# ---------------------------------------------------------------------------
set(SCENE_DIR "${ORCINUS_ANDROID_DIR}/render/scene/src/main/cpp")
set(SCENE_TESTS_DIR "${ORCINUS_ANDROID_DIR}/render/scene/src/test/cpp")
add_library(orcinus_mesh_tree STATIC "${SCENE_DIR}/mesh_tree.cpp")
target_include_directories(orcinus_mesh_tree PUBLIC "${SCENE_DIR}")
# As the Android build: no fused multiply-add, so a ray meets the triangles the Kotlin tests expect.
target_compile_options(orcinus_mesh_tree PRIVATE -ffp-contract=off)
add_library(orcinus_convex_hull STATIC "${SCENE_DIR}/convex_hull.cpp")
target_include_directories(orcinus_convex_hull PUBLIC "${SCENE_DIR}")
target_link_libraries(orcinus_convex_hull PRIVATE qhull)

# ---------------------------------------------------------------------------
# OrcaEngine.framework: what the app links, as the Android version's
# liborcinus_engine.so. The engine, its dependencies and the facade go into
# one dynamic framework that exports only the facade and the calls of
# bridge/generated (bridge/OrcaEngine.exports); everything they do not reach
# is stripped. scripts/generate-native-bridge.py writes those calls from the
# facade's header: each catches the C++ exceptions that escape the facade and
# takes callbacks as C functions. Swift imports the framework as a C++ module
# (bridge/module.modulemap). scripts/package-engine.sh makes the XCFramework
# of both platforms.
# ---------------------------------------------------------------------------
set(ORCA_ENGINE_HEADERS
    "${ADAPTER_DIR}/orca_engine_adapter.hpp"
    "${CMAKE_CURRENT_LIST_DIR}/bridge/generated/orca_bridge_calls.hpp"
    "${CMAKE_CURRENT_LIST_DIR}/bridge/toolpaths_viewer.hpp"
    "${CMAKE_CURRENT_LIST_DIR}/bridge/thread_pool.hpp"
    "${CMAKE_CURRENT_LIST_DIR}/bridge/memory.hpp"
    "${SCENE_DIR}/mesh_tree.hpp"
    "${SCENE_DIR}/convex_hull.hpp"
)
add_library(
    OrcaEngine SHARED
    "${CMAKE_CURRENT_LIST_DIR}/bridge/generated/orca_bridge_calls.cpp"
    # The G-code viewer: libvgcode drawing the toolpaths file the engine writes.
    "${CMAKE_CURRENT_LIST_DIR}/bridge/toolpaths_viewer.cpp"
    # Orca's rendezvous of the pool's threads, which may otherwise hang the first slice.
    "${CMAKE_CURRENT_LIST_DIR}/bridge/thread_pool.cpp"
    # The memory a finished slice leaves in TBB's allocator.
    "${CMAKE_CURRENT_LIST_DIR}/bridge/memory.cpp"
    ${ORCA_ENGINE_HEADERS}
)
find_library(OPENGLES OpenGLES REQUIRED)
target_link_libraries(OrcaEngine PRIVATE orca_engine_adapter libvgcode orcinus_toolpaths_file ${OPENGLES})
# The viewer's patched API (libvgcode-opengl-es.patch), before upstream's
# headers, as the Android version's toolpaths library; the engine only
# converts toolpaths, as upstream does.
target_include_directories(OrcaEngine BEFORE PRIVATE "${LIBVGCODE_PATCHED_ROOT}")
# The 3D view's helpers go in whole: nothing in the framework calls them, and the app reaches them through the exports.
target_link_libraries(OrcaEngine PRIVATE "$<LINK_LIBRARY:WHOLE_ARCHIVE,orcinus_mesh_tree>" "$<LINK_LIBRARY:WHOLE_ARCHIVE,orcinus_convex_hull>")
if(ORCINUS_IOS_SDK STREQUAL "iphoneos")
    set(ORCINUS_BUNDLE_PLATFORM iPhoneOS)
else()
    set(ORCINUS_BUNDLE_PLATFORM iPhoneSimulator)
endif()
configure_file("${CMAKE_CURRENT_LIST_DIR}/bridge/Info.plist.in" "${CMAKE_CURRENT_BINARY_DIR}/OrcaEngine-Info.plist" @ONLY)
set_target_properties(
    OrcaEngine
    PROPERTIES
        FRAMEWORK TRUE
        PUBLIC_HEADER "${ORCA_ENGINE_HEADERS}"
        MACOSX_FRAMEWORK_INFO_PLIST "${CMAKE_CURRENT_BINARY_DIR}/OrcaEngine-Info.plist"
        INSTALL_NAME_DIR "@rpath"
        BUILD_WITH_INSTALL_NAME_DIR TRUE
        # No path of this Mac in the framework's run path.
        BUILD_WITH_INSTALL_RPATH TRUE
)
target_link_options(
    OrcaEngine
    PRIVATE
        "LINKER:-exported_symbols_list,${CMAKE_CURRENT_LIST_DIR}/bridge/OrcaEngine.exports"
        "LINKER:-dead_strip"
)
set_property(TARGET OrcaEngine APPEND PROPERTY LINK_DEPENDS "${CMAKE_CURRENT_LIST_DIR}/bridge/OrcaEngine.exports")
add_custom_command(
    TARGET OrcaEngine POST_BUILD
    COMMAND "${CMAKE_COMMAND}" -E make_directory "$<TARGET_BUNDLE_DIR:OrcaEngine>/Modules"
    COMMAND "${CMAKE_COMMAND}" -E copy "${CMAKE_CURRENT_LIST_DIR}/bridge/module.modulemap" "$<TARGET_BUNDLE_DIR:OrcaEngine>/Modules/module.modulemap"
)

# ---------------------------------------------------------------------------
# Upstream Catch2 suites, run in the iOS Simulator through scripts/engine-test.sh.
# ---------------------------------------------------------------------------
if(ENGINE_BUILD_TESTS)
    set(ORCA_TESTS_DIR "${ORCA_UPSTREAM_DIR}/tests")
    add_subdirectory("${ORCA_TESTS_DIR}/catch2" "${CMAKE_CURRENT_BINARY_DIR}/tests/catch2")

    # Replacements for the helpers defined in upstream tests/CMakeLists.txt.
    # A simulator process reads the Mac's file system, so the suites use the
    # test data straight from the submodule.
    add_library(test_common INTERFACE)
    target_compile_definitions(test_common INTERFACE TEST_DATA_DIR=R"\(${ORCA_TESTS_DIR}/data\)"
                               PROFILES_DIR=R"\(${ORCA_UPSTREAM_DIR}/resources/profiles\)" CATCH_CONFIG_FAST_COMPILE)
    target_include_directories(test_common INTERFACE "${ORCA_TESTS_DIR}" "${LIBDIR}")
    function(orcaslicer_copy_test_dlls)
    endfunction()
    function(orcaslicer_discover_tests TARGET)
    endfunction()

    add_subdirectory("${ORCA_TESTS_DIR}/libslic3r" "${CMAKE_CURRENT_BINARY_DIR}/tests/libslic3r")
    add_subdirectory("${ORCA_TESTS_DIR}/fff_print" "${CMAKE_CURRENT_BINARY_DIR}/tests/fff_print")

    # The facade's suite. scripts/engine-test.sh lays out this directory as the
    # Android script lays out the device's: Orca's resources and test data, an
    # empty data directory, and a temporary one.
    set(ENGINE_DEVICE_TEST_DIR "${CMAKE_CURRENT_BINARY_DIR}/tests/orca_engine_adapter/device")
    add_executable(orca_engine_adapter_tests "${ADAPTER_TESTS_DIR}/orca_engine_adapter_tests.cpp")
    target_link_libraries(orca_engine_adapter_tests PRIVATE orca_engine_adapter orcinus_toolpaths_file boost_libs Catch2::Catch2WithMain)
    target_compile_definitions(orca_engine_adapter_tests PRIVATE ENGINE_DEVICE_TEST_DIR="${ENGINE_DEVICE_TEST_DIR}")
    set_target_properties(orca_engine_adapter_tests PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/tests/orca_engine_adapter")

    # The 3D view's triangle tree, the Android version's suite.
    add_executable(orcinus_mesh_tree_tests "${SCENE_TESTS_DIR}/mesh_tree_tests.cpp")
    target_link_libraries(orcinus_mesh_tree_tests PRIVATE orcinus_mesh_tree Catch2::Catch2WithMain)
    target_compile_options(orcinus_mesh_tree_tests PRIVATE -ffp-contract=off)
    set_target_properties(orcinus_mesh_tree_tests PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/tests/mesh_tree")

    # Slices one model through the facade, for the comparison with desktop OrcaSlicer.
    add_executable(orca_engine_slice "${ADAPTER_TESTS_DIR}/orca_engine_slice.cpp")
    target_link_libraries(orca_engine_slice PRIVATE orca_engine_adapter)
    set_target_properties(orca_engine_slice PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/tests/golden")
endif()
