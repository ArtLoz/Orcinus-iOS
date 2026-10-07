# libslic3r needs OpenSSL only for the MD5 API: bbl_calc_md5() in utils.cpp and
# the G-code digests written by Format/bbs_3mf.cpp. Upstream's recipe builds
# OpenSSL 1.1.1w with Perl Configure, but its Apple branch targets macOS
# (darwin64-<arch>-cc and -mmacosx-version-min). This builds the same archive
# with the same options for OpenSSL's own iOS targets.

orca_recipe_download("${ORCA_DEPS_DIR}/OpenSSL/OpenSSL.cmake" openssl_urls openssl_sha256)

if(CMAKE_OSX_SYSROOT MATCHES "[Ss]imulator")
    # iossimulator-xcrun sets no architecture of its own. Configure reads a bare
    # "arm64" as a second target; %20 is its own escape for a flag's argument.
    set(openssl_target iossimulator-xcrun -arch%20arm64 -mios-simulator-version-min=${CMAKE_OSX_DEPLOYMENT_TARGET})
else()
    # ios64-xcrun asks for iOS 7; the later flag wins.
    set(openssl_target ios64-xcrun -mios-version-min=${CMAKE_OSX_DEPLOYMENT_TARGET})
endif()

ExternalProject_Add(dep_OpenSSL
    EXCLUDE_FROM_ALL ON
    URL ${openssl_urls}
    URL_HASH SHA256=${openssl_sha256}
    DOWNLOAD_DIR ${DEP_DOWNLOAD_DIR}/OpenSSL
    CONFIGURE_COMMAND ./Configure ${openssl_target}
        "--openssldir=${DESTDIR}"
        "--prefix=${DESTDIR}"
        no-shared
        no-asm
        no-ssl3-method
        no-dynamic-engine
    BUILD_IN_SOURCE ON
    BUILD_COMMAND make -j${NPROC}
    INSTALL_COMMAND make -j${NPROC} install_sw
)
# Upstream also copies deps/OpenSSL/openssl into the prefix: CMake package files
# for MSVC configurations of OpenSSL 1.1.1k. The engine finds OpenSSL with
# CMake's FindOpenSSL module, as the Android build does, so they are left out.
