# iOS target shared by the OrcaSlicer engine and every dependency sub-build.
# The superbuild forwards only CMAKE_TOOLCHAIN_FILE to dependencies, so the
# platform, SDK, architecture, deployment target, and flags are all set here.
# Use it through ios-simulator.toolchain.cmake or ios-device.toolchain.cmake,
# which choose the SDK.

if(NOT ORCINUS_IOS_SDK MATCHES "^(iphoneos|iphonesimulator)$")
    message(FATAL_ERROR "Configure with ios-simulator.toolchain.cmake or ios-device.toolchain.cmake")
endif()

set(ORCINUS_IOS_DEPLOYMENT_TARGET 18.0)

set(CMAKE_SYSTEM_NAME iOS)
set(CMAKE_OSX_SYSROOT ${ORCINUS_IOS_SDK})
set(CMAKE_OSX_ARCHITECTURES arm64)
set(CMAKE_OSX_DEPLOYMENT_TARGET ${ORCINUS_IOS_DEPLOYMENT_TARGET})
# Empty for an iOS target otherwise; libjpeg-turbo chooses its SIMD code by it.
set(CMAKE_SYSTEM_PROCESSOR aarch64)

# The dependencies install command-line tools (Qhull, libpng, libjpeg-turbo,
# Expat), and the engine builds Orca's test suites as executables that run
# with `simctl spawn`. On iOS CMake would otherwise make each an app bundle.
set(CMAKE_MACOSX_BUNDLE OFF)

# AArch64 clang fuses a*b+c into FMA instructions by default, which changes the
# last bits of Orca's geometry compared with desktop x86-64 builds. The Android
# build turns it off for the same reason.
set(CMAKE_C_FLAGS_INIT "-ffp-contract=off")
set(CMAKE_CXX_FLAGS_INIT "-ffp-contract=off")
set(CMAKE_OBJC_FLAGS_INIT "-ffp-contract=off")
set(CMAKE_OBJCXX_FLAGS_INIT "-ffp-contract=off")

# Libraries, headers, and packages come from the iOS SDK and the dependency
# prefix (CMAKE_FIND_ROOT_PATH), never from the Mac: Homebrew's macOS builds of
# the same libraries would otherwise be found first. Programs come from the Mac.
execute_process(
    COMMAND xcrun --sdk ${ORCINUS_IOS_SDK} --show-sdk-path
    OUTPUT_VARIABLE _orcinus_sdk_path
    OUTPUT_STRIP_TRAILING_WHITESPACE
    COMMAND_ERROR_IS_FATAL ANY
)
list(APPEND CMAKE_FIND_ROOT_PATH "${_orcinus_sdk_path}")
list(REMOVE_DUPLICATES CMAKE_FIND_ROOT_PATH)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
