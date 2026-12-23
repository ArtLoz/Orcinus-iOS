#include "release_memory.hpp"

#include <atomic>
#include <chrono>
#include <thread>

#include <malloc/malloc.h>
#include <tbb/blocked_range.h>
#include <tbb/parallel_for.h>
#include <tbb/scalable_allocator.h>
#include <tbb/task_arena.h>

namespace orcinus {

void release_memory()
{
    // A task for each thread, which holds it until the others have come: else
    // one thread would take several. TBB promises no thread, so not for long.
    const int threads = tbb::this_task_arena::max_concurrency();
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(100);
    std::atomic<int> arrived{0};
    tbb::parallel_for(tbb::blocked_range<int>(0, threads, 1), [&](const tbb::blocked_range<int>&) {
        scalable_allocation_command(TBBMALLOC_CLEAN_THREAD_BUFFERS, nullptr);
        ++arrived;
        while (arrived < threads && std::chrono::steady_clock::now() < deadline) {
            std::this_thread::yield();
        }
    }, tbb::simple_partitioner());
    scalable_allocation_command(TBBMALLOC_CLEAN_ALL_BUFFERS, nullptr);
    malloc_zone_pressure_relief(nullptr, 0);
}

}  // namespace orcinus
