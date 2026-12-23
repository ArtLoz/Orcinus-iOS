#pragma once

namespace orcinus {

// Gives the memory that is free, but kept by the allocators, back to the
// system: iOS closes an app by what it holds, used or not.
//
// OrcaSlicer's points are in the memory of TBB's allocator, where a thread
// allocates from blocks of its own. What another thread frees in them waits
// until their owner takes it back, so after a slice, which the pool's threads
// made and the calling thread destroys, hundreds of megabytes stay. Every
// thread of the pool is therefore asked to give back its own.
void release_memory();

}  // namespace orcinus
