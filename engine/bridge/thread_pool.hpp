#pragma once

namespace orcinus::bridge {

// Makes Orca's once-per-process rendezvous of the thread pool's threads pass
// with the calling thread alone. Call it before the first slice.
//
// Print::process() first calls name_tbb_thread_pool_threads_set_locale(), which
// holds every thread that arrives until as many have come as the arena allows.
// TBB promises no such number: a worker that went to sleep after earlier work
// may stay asleep, and then the first slice waits for ever at 0 %, where not
// even Cancel reaches it. Seen in the app, and in 5 of 300 processes that used
// the pool before. In an arena of one thread the rendezvous waits for nobody,
// and it does not run again.
//
// What the workers go without: their names (slic3r_tbb_N), and the "C" locale,
// which every thread of an iOS app has, as the app never calls setlocale().
void prepare_thread_pool();

}  // namespace orcinus::bridge
