#include "memory.hpp"

#include "release_memory.hpp"

namespace orcinus::bridge {

void release_unused_memory()
{
    release_memory();
}

}  // namespace orcinus::bridge
