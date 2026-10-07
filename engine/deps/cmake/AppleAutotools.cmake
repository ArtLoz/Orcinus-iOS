include_guard(GLOBAL)

# Autotools dependencies (GMP, MPFR) are cross-compiled for iOS with Xcode's
# clang from the Mac's own shell. Upstream's recipes describe a macOS build
# (-mmacosx-version-min, an -apple-darwin --host for the host's architecture),
# so this helper takes from them only what pins the dependency: the archive's
# URL and SHA256, and the patches.

# Reads the download URLs and SHA256 of an upstream recipe that calls
# ExternalProject_Add directly, so the pinned archive stays OrcaSlicer's.
function(orca_recipe_download recipe out_urls out_sha256)
    file(STRINGS "${recipe}" lines)
    set(urls "")
    set(sha256 "")
    foreach(line IN LISTS lines)
        string(REGEX REPLACE "#.*$" "" line "${line}")
        string(REGEX MATCHALL "https?://[^ \t\"]+\\.tar\\.[a-z0-9]+" found "${line}")
        list(APPEND urls ${found})
        if(line MATCHES "URL_HASH[ \t]+SHA256=([0-9a-fA-F]+)")
            set(sha256 "${CMAKE_MATCH_1}")
        endif()
    endforeach()
    if(NOT urls OR NOT sha256)
        message(FATAL_ERROR "Cannot read the archive URL and SHA256 from ${recipe}")
    endif()
    set(${out_urls} "${urls}" PARENT_SCOPE)
    set(${out_sha256} "${sha256}" PARENT_SCOPE)
endfunction()

# The iOS target as clang names it. The simulator is a platform of its own, not
# a flavour of the device: its objects carry another Mach-O platform.
if(CMAKE_OSX_SYSROOT MATCHES "[Ss]imulator")
    set(ORCINUS_CLANG_TARGET "arm64-apple-ios${CMAKE_OSX_DEPLOYMENT_TARGET}-simulator")
else()
    set(ORCINUS_CLANG_TARGET "arm64-apple-ios${CMAKE_OSX_DEPLOYMENT_TARGET}")
endif()

# apple_autotools_project(<Name>
#     RECIPE <upstream recipe providing URL and SHA256>
#     [PATCHES <patch>...]
#     [BEFORE_CONFIGURE <shell command>]
#     CFLAGS <flags>
#     CONFIGURE_ARGS <arg>...
#     [DEPENDS <target>...])
#
# --host names the Darwin flavour of the target CPU, which selects the Mach-O
# syntax of GMP's assembly as on macOS; --build is the Mac as config.guess
# describes it. The two differ, so configure treats the build as a cross build
# and never runs what it compiles for iOS.
function(apple_autotools_project name)
    cmake_parse_arguments(A "" "RECIPE;BEFORE_CONFIGURE;CFLAGS" "PATCHES;CONFIGURE_ARGS;DEPENDS" ${ARGN})
    orca_recipe_download("${A_RECIPE}" urls sha256)

    set(source_dir "${CMAKE_BINARY_DIR}/dep_${name}-prefix/src/dep_${name}")
    set(script_dir "${CMAKE_BINARY_DIR}/autotools/${name}")
    list(JOIN A_CONFIGURE_ARGS " " configure_args)

    foreach(tool clang clang++ nm strip)
        execute_process(
            COMMAND xcrun --find ${tool}
            OUTPUT_VARIABLE path
            OUTPUT_STRIP_TRAILING_WHITESPACE
            COMMAND_ERROR_IS_FATAL ANY
        )
        string(REPLACE "+" "x" variable "${tool}")
        set(tool_${variable} "${path}")
    endforeach()

    set(env_script "${script_dir}/env.sh")
    file(CONFIGURE OUTPUT "${env_script}" @ONLY CONTENT [[
set -eu
SOURCE_DIR='@source_dir@'
PREFIX='@DESTDIR@'
export CC='@tool_clang@ -target @ORCINUS_CLANG_TARGET@ -isysroot @CMAKE_OSX_SYSROOT@'
export CXX='@tool_clangxx@ -target @ORCINUS_CLANG_TARGET@ -isysroot @CMAKE_OSX_SYSROOT@'
export AR='@CMAKE_AR@' RANLIB='@CMAKE_RANLIB@' NM='@tool_nm@' STRIP='@tool_strip@'
# GMP compiles and runs generator programs during its own build; they target the Mac.
export CC_FOR_BUILD=/usr/bin/cc
export CFLAGS='@A_CFLAGS@'
export CXXFLAGS='@A_CFLAGS@'
# autoreconf runs libtoolize, which Homebrew installs as glibtoolize.
LIBTOOLIZE="${LIBTOOLIZE:-$(command -v libtoolize || command -v glibtoolize || true)}"
export LIBTOOLIZE
cd "$SOURCE_DIR"
]])
    file(CONFIGURE OUTPUT "${script_dir}/configure.sh" @ONLY CONTENT [[
. '@env_script@'
@A_BEFORE_CONFIGURE@
./configure --host=aarch64-apple-darwin --build="$(./config.guess)" --prefix="$PREFIX" @configure_args@
]])
    file(CONFIGURE OUTPUT "${script_dir}/build.sh" @ONLY CONTENT [[
. '@env_script@'
make -j@NPROC@
]])
    file(CONFIGURE OUTPUT "${script_dir}/install.sh" @ONLY CONTENT [[
. '@env_script@'
make install
]])

    set(patch_command "")
    if(A_PATCHES)
        set(patch_command PATCH_COMMAND ${GIT_EXECUTABLE} apply --verbose ${A_PATCHES})
    endif()

    ExternalProject_Add(
        dep_${name}
        EXCLUDE_FROM_ALL ON
        URL ${urls}
        URL_HASH SHA256=${sha256}
        DOWNLOAD_DIR "${DEP_DOWNLOAD_DIR}/${name}"
        SOURCE_DIR "${source_dir}"
        BUILD_IN_SOURCE ON
        ${patch_command}
        CONFIGURE_COMMAND /bin/sh "${script_dir}/configure.sh"
        BUILD_COMMAND /bin/sh "${script_dir}/build.sh"
        INSTALL_COMMAND /bin/sh "${script_dir}/install.sh"
        DEPENDS ${A_DEPENDS}
    )
endfunction()
