#pragma once

// iOS has no EGL. libvgcode's glad (glad/src/gles2.c, built with
// GLAD_GLES2_USE_SYSTEM_EGL as on Android) needs only eglGetProcAddress and its
// pointer type to compile its loader. On iOS that loader is not called
// (patches/libvgcode-ios-gles-loader.patch): OpenGLES.framework exports every
// entry point, which is also what this lookup returns.

#include <dlfcn.h>

typedef void (*__eglMustCastToProperFunctionPointerType)(void);

static inline __eglMustCastToProperFunctionPointerType orcinus_egl_get_proc_address(const char* procname)
{
    return (__eglMustCastToProperFunctionPointerType)dlsym(RTLD_DEFAULT, procname);
}

// A pointer, as EGL's is, since the loader compares it with NULL.
static __eglMustCastToProperFunctionPointerType (*const eglGetProcAddress)(const char*) = orcinus_egl_get_proc_address;
