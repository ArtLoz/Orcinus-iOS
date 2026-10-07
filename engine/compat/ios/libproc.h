// <libproc.h> for iOS, where the SDK has none.
//
// libslic3r's utils.cpp includes <libproc.h> on every Apple platform for
// get_process_name(), which asks proc_pidpath() for a process's executable.
// An iOS app is a single process that cannot inspect others, so the only
// answerable case is its own executable, which is the case Orca compares
// against (Format/bbs_3mf.cpp: get_process_name(pid) == get_process_name(0)).
//
// Only the iOS engine build puts this directory on libslic3r's include path,
// so utils.cpp compiles unchanged. Remove it if upstream stops including
// <libproc.h> on iOS.
#pragma once

#include <errno.h>
#include <mach-o/dyld.h>
#include <stdint.h>
#include <string.h>
#include <sys/param.h>
#include <unistd.h>

#define PROC_PIDPATHINFO_MAXSIZE (4 * MAXPATHLEN)

static inline int proc_pidpath(int pid, void *buffer, uint32_t buffersize)
{
    if (pid != getpid()) {
        errno = ESRCH;
        return 0;
    }
    uint32_t size = buffersize;
    if (_NSGetExecutablePath((char *)buffer, &size) != 0) {
        errno = ENAMETOOLONG;
        return 0;
    }
    return (int)strlen((const char *)buffer);
}
