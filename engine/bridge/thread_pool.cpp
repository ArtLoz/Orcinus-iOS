#include "thread_pool.hpp"

#include <tbb/task_arena.h>

#include "libslic3r/Thread.hpp"

namespace orcinus::bridge {

void prepare_thread_pool()
{
    tbb::task_arena alone(1);
    alone.execute([] { Slic3r::name_tbb_thread_pool_threads_set_locale(); });
}

}  // namespace orcinus::bridge
