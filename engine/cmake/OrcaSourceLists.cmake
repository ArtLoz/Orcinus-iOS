include_guard(GLOBAL)

# Reads a source list from one of OrcaSlicer's own CMakeLists.txt files, so
# files added or removed upstream reach the iOS build without manual edits.
# The shared adapter's list is read the same way from the Android version's.
#
#   orca_read_cmake_list(<cmake-file> <regex-of-opening> <out-var>)
#
# <regex-of-opening> matches the text before the list, for example
# "set\\(lisbslic3r_sources". Comments are ignored, and variables an entry
# names, such as ${LIBDIR}, take their values in the including build.
function(orca_read_cmake_list cmake_file opening out_var)
    file(READ "${cmake_file}" content)
    # Comments go first, so that a parenthesis in one does not end the list.
    string(REGEX REPLACE "#[^\n]*" "" content "${content}")
    string(REGEX MATCH "${opening}[^)]*\\)" block "${content}")
    if(NOT block)
        message(FATAL_ERROR "Cannot find '${opening}' in ${cmake_file}; review the iOS engine build")
    endif()
    string(REGEX REPLACE "^${opening}" "" block "${block}")
    string(REGEX REPLACE "\\)$" "" block "${block}")
    string(REPLACE ";" "\\;" block "${block}")
    string(REPLACE "\n" ";" lines "${block}")

    set(entries "")
    foreach(line IN LISTS lines)
        string(STRIP "${line}" line)
        if(line)
            separate_arguments(words UNIX_COMMAND "${line}")
            list(APPEND entries ${words})
        endif()
    endforeach()
    string(CONFIGURE "${entries}" entries)
    set(${out_var} "${entries}" PARENT_SCOPE)
endfunction()

# Removes iOS exclusions from an upstream list. Every exclusion must still
# exist upstream; otherwise the build stops so the exclusion is reviewed.
function(orca_exclude_sources list_var)
    set(sources "${${list_var}}")
    foreach(excluded IN LISTS ARGN)
        list(FIND sources "${excluded}" index)
        if(index EQUAL -1)
            message(FATAL_ERROR "Excluded source '${excluded}' no longer exists upstream; update the iOS exclusion list")
        endif()
        list(REMOVE_ITEM sources "${excluded}")
    endforeach()
    set(${list_var} "${sources}" PARENT_SCOPE)
endfunction()
