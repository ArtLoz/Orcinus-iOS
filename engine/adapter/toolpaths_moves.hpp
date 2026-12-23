#pragma once

// The moves of a toolpaths file (toolpaths_file.hpp) many at a time.
//
// write_file() and read_file() hand a move over field by field, which is 25
// calls of the C library a move, each of which takes the file's lock: the
// 8.6 million moves of a large coloured print took an iPad 5 seconds to write
// and 7 to read. Here a part of them goes in one call, and the reading is
// shared among threads. The file is the same.
//
// The app itself has the engine write a file of its own kind (mapped_files): the
// vertices are there as the viewer keeps them, so it maps the file and reads none
// of it. On an iPad with 4 GB, whose memory a large slice has just filled, a file
// of 700 MB beside its copy in the viewer's memory had the system write out and
// read in the same pages for 6 seconds.
//
// Its layout: MappedHeader; the vertices from the offset it names, a whole number
// of pages; from the tail it names on, what follows the moves in a toolpaths file.

#include "toolpaths_file.hpp"

#include <algorithm>
#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <string>
#include <thread>
#include <type_traits>
#include <utility>
#include <vector>

#include <unistd.h>

namespace orcinus::toolpaths {

static_assert(FILE_VERSION == 6, "write_file() changed: change Move and read_file_in_parts() too");

// A move as write_file() lays it out.
#pragma pack(push, 1)
struct Move {
    libvgcode::Vec3 position;
    float height;
    float width;
    float feedrate;
    float actual_feedrate;
    float mm3_per_mm;
    float fan_speed;
    float temperature;
    float weight;
    std::uint8_t role;
    std::uint8_t type;
    std::uint32_t gcode_id;
    std::uint32_t layer_id;
    std::uint8_t extruder_id;
    std::uint8_t color_id;
    std::array<float, libvgcode::TIME_MODES_COUNT> times;
    float layer_duration;
    float pressure_advance;
    float acceleration;
    float jerk;
};
#pragma pack(pop)
static_assert(sizeof(Move) == 80, "write_file() leaves no gaps");

inline constexpr std::size_t PART_MOVES = 1 << 15;

// The vertices as write_file() writes them, their layers counted from first_layer.
template <typename Vertices>
bool write_moves(std::FILE* file, const Vertices& vertices, std::uint32_t first_layer)
{
    std::vector<Move> part;
    for (std::size_t begin = 0; begin < vertices.size(); begin += part.size()) {
        part.resize(std::min(PART_MOVES, vertices.size() - begin));
        for (std::size_t i = 0; i < part.size(); ++i) {
            const libvgcode::PathVertex& vertex = vertices[begin + i];
            Move& move = part[i];
            move.position = vertex.position;
            move.height = vertex.height;
            move.width = vertex.width;
            move.feedrate = vertex.feedrate;
            move.actual_feedrate = vertex.actual_feedrate;
            move.mm3_per_mm = vertex.mm3_per_mm;
            move.fan_speed = vertex.fan_speed;
            move.temperature = vertex.temperature;
#if VGCODE_ENABLE_COG_AND_TOOL_MARKERS
            move.weight = vertex.weight;
#else
            move.weight = 0.0f;
#endif
            move.role = static_cast<std::uint8_t>(vertex.role);
            move.type = static_cast<std::uint8_t>(vertex.type);
            move.gcode_id = vertex.gcode_id;
            move.layer_id = first_layer + vertex.layer_id;
            move.extruder_id = vertex.extruder_id;
            move.color_id = vertex.color_id;
            move.times = vertex.times;
            move.layer_duration = vertex.layer_duration;
            move.pressure_advance = vertex.pressure_advance;
            move.acceleration = vertex.acceleration;
            move.jerk = vertex.jerk;
        }
        if (std::fwrite(part.data(), sizeof(Move), part.size(), file) != part.size()) {
            return false;
        }
    }
    return true;
}

// Whether MovesFile writes files the viewer maps. The app's bridge says so; the
// Android version's tests read theirs with read_file().
inline std::atomic<bool> mapped_files{false};

inline constexpr std::array<char, 4> MAPPED_MAGIC{'O', 'T', 'P', 'M'};
// Raise it when the vertices or what follows them change without a change of size.
inline constexpr std::uint32_t MAPPED_VERSION = 1;
// The page of every iPhone and iPad, and of this Mac.
inline constexpr std::uint64_t MAPPED_VERTICES_OFFSET = 16384;

struct MappedHeader {
    std::array<char, 4> magic{};
    std::uint32_t version{0};
    std::uint32_t vertex_size{0};
    std::uint32_t spiral_vase_mode{0};
    std::uint64_t vertices_offset{0};
    std::uint64_t vertices_count{0};
    std::uint64_t tail_offset{0};
};
static_assert(std::is_trivially_copyable_v<libvgcode::PathVertex>, "the file holds the bytes of a vertex");

// A toolpaths file whose moves come part after part.
class MovesFile
{
public:
    MovesFile(const std::string& path, bool spiral_vase_mode)
        : m_file(std::fopen(path.c_str(), "wb")), m_mapped(mapped_files), m_spiral_vase_mode(spiral_vase_mode)
    {
        if (!m_file) {
            return;
        }
        using detail::put;
        std::FILE* out = m_file.get();
        std::setvbuf(out, nullptr, _IOFBF, detail::BUFFER_SIZE);
        if (m_mapped) {
            m_ok = fseeko(out, static_cast<off_t>(MAPPED_VERTICES_OFFSET), SEEK_SET) == 0;
        } else {
            m_ok = std::fwrite(FILE_MAGIC.data(), 1, FILE_MAGIC.size(), out) == FILE_MAGIC.size() && put(out, FILE_VERSION) &&
                put(out, static_cast<std::uint8_t>(m_spiral_vase_mode ? 1 : 0));
            m_count_position = ftello(out);
            m_ok = m_ok && m_count_position > 0 && put(out, m_count);
        }
    }

    // The vertices, their layers counted from first_layer; false once something could not be written.
    template <typename Vertices>
    bool write(Vertices& vertices, std::uint32_t first_layer)
    {
        if (!m_ok) {
            return false;
        }
        if (m_mapped) {
            for (libvgcode::PathVertex& vertex : vertices) {
                vertex.layer_id += first_layer;
            }
            m_ok = std::fwrite(vertices.data(), sizeof(libvgcode::PathVertex), vertices.size(), m_file.get()) == vertices.size();
        } else {
            m_ok = write_moves(m_file.get(), vertices, first_layer);
        }
        m_count += vertices.size();
        return m_ok;
    }

    // What follows the moves; whether the whole file is written.
    bool finish(const libvgcode::GCodeInputData& data, const Statistics& statistics, const Belt& belt, const std::vector<Mass>& masses)
    {
        using detail::put;
        std::FILE* out = m_file.get();
        const off_t tail = m_ok ? ftello(out) : -1;
        m_ok = tail >= 0 && detail::put_palette(out, data.tools_colors) && detail::put_palette(out, data.color_print_colors) &&
            detail::put_statistics(out, statistics) && detail::put_belt(out, belt) && detail::put_masses(out, masses);
        if (m_mapped) {
            const MappedHeader header{
                MAPPED_MAGIC, MAPPED_VERSION, sizeof(libvgcode::PathVertex), m_spiral_vase_mode ? 1u : 0u,
                MAPPED_VERTICES_OFFSET, m_count, static_cast<std::uint64_t>(tail)
            };
            m_ok = m_ok && fseeko(out, 0, SEEK_SET) == 0 && put(out, header);
        } else {
            m_ok = m_ok && fseeko(out, m_count_position, SEEK_SET) == 0 && put(out, m_count);
        }
        return m_ok && std::fflush(out) == 0;
    }

private:
    detail::File m_file;
    bool m_mapped;
    bool m_spiral_vase_mode;
    bool m_ok{false};
    off_t m_count_position{0};
    std::uint64_t m_count{0};
};

namespace detail {

// What follows the moves of a file, from where it stands; the vertices are in data already.
inline bool get_tail(
    std::FILE* file,
    libvgcode::GCodeInputData&& moves,
    libvgcode::GCodeInputData& data,
    Statistics& statistics,
    Belt& belt,
    std::vector<Mass>& masses
)
{
    Statistics result_statistics;
    Belt result_belt;
    std::vector<Mass> result_masses;
    if (!get_palette(file, moves.tools_colors) || !get_palette(file, moves.color_print_colors) ||
        !get_statistics(file, result_statistics) || !get_belt(file, result_belt) || !get_masses(file, result_masses)) {
        return false;
    }
    data = std::move(moves);
    statistics = std::move(result_statistics);
    belt = std::move(result_belt);
    masses = std::move(result_masses);
    return true;
}

// The moves [begin, end) of the file, which start at position; false when one is not a move.
template <typename Vertices>
bool read_moves(int file, off_t position, std::size_t begin, std::size_t end, Vertices& vertices)
{
    std::vector<Move> part;
    for (; begin < end; begin += part.size()) {
        part.resize(std::min(PART_MOVES, end - begin));
        const std::size_t bytes = part.size() * sizeof(Move);
        for (std::size_t done = 0; done < bytes;) {
            const ssize_t read = pread(
                file, reinterpret_cast<char*>(part.data()) + done, bytes - done,
                position + static_cast<off_t>(begin * sizeof(Move) + done)
            );
            if (read <= 0) {
                return false;
            }
            done += static_cast<std::size_t>(read);
        }
        for (std::size_t i = 0; i < part.size(); ++i) {
            const Move& move = part[i];
            if (move.role >= static_cast<std::uint8_t>(libvgcode::EGCodeExtrusionRole::COUNT) ||
                move.type >= static_cast<std::uint8_t>(libvgcode::EMoveType::COUNT)) {
                return false;
            }
            libvgcode::PathVertex& vertex = vertices[begin + i];
            vertex.position = move.position;
            vertex.height = move.height;
            vertex.width = move.width;
            vertex.feedrate = move.feedrate;
            vertex.actual_feedrate = move.actual_feedrate;
            vertex.mm3_per_mm = move.mm3_per_mm;
            vertex.fan_speed = move.fan_speed;
            vertex.temperature = move.temperature;
#if VGCODE_ENABLE_COG_AND_TOOL_MARKERS
            vertex.weight = move.weight;
#endif
            vertex.role = static_cast<libvgcode::EGCodeExtrusionRole>(move.role);
            vertex.type = static_cast<libvgcode::EMoveType>(move.type);
            vertex.gcode_id = move.gcode_id;
            vertex.layer_id = move.layer_id;
            vertex.extruder_id = move.extruder_id;
            vertex.color_id = move.color_id;
            vertex.times = move.times;
            vertex.layer_duration = move.layer_duration;
            vertex.pressure_advance = move.pressure_advance;
            vertex.acceleration = move.acceleration;
            vertex.jerk = move.jerk;
        }
    }
    return true;
}

} // namespace detail

// read_file(), its moves in parts.
inline bool read_file_in_parts(
    const std::string& path,
    libvgcode::GCodeInputData& data,
    Statistics& statistics,
    Belt& belt,
    std::vector<Mass>& masses
)
{
    using detail::get;
    const detail::File file{std::fopen(path.c_str(), "rb")};
    if (!file) {
        return false;
    }
    std::FILE* in = file.get();
    std::array<char, 4> magic{};
    std::uint32_t version = 0;
    std::uint8_t spiral_vase_mode = 0;
    std::uint64_t count = 0;
    if (std::fread(magic.data(), 1, magic.size(), in) != magic.size() || magic != FILE_MAGIC ||
        !get(in, version) || version != FILE_VERSION || !get(in, spiral_vase_mode) || !get(in, count)) {
        return false;
    }
    const off_t position = ftello(in);
    // A file cut short names more moves than it holds.
    if (position < 0 || fseeko(in, 0, SEEK_END) != 0 ||
        count > static_cast<std::uint64_t>(ftello(in) - position) / sizeof(Move)) {
        return false;
    }

    libvgcode::GCodeInputData result;
    result.spiral_vase_mode = spiral_vase_mode != 0;
    result.vertices.resize(static_cast<std::size_t>(count));
    const std::size_t threads_count = std::clamp<std::size_t>(std::thread::hardware_concurrency(), 1, 6);
    std::atomic<bool> ok{true};
    std::vector<std::thread> threads;
    for (std::size_t i = 0; i < threads_count; ++i) {
        const std::size_t begin = static_cast<std::size_t>(count) * i / threads_count;
        const std::size_t end = static_cast<std::size_t>(count) * (i + 1) / threads_count;
        threads.emplace_back([&, begin, end] {
            if (!detail::read_moves(fileno(in), position, begin, end, result.vertices)) {
                ok = false;
            }
        });
    }
    for (std::thread& thread : threads) {
        thread.join();
    }

    return ok && fseeko(in, position + static_cast<off_t>(count * sizeof(Move)), SEEK_SET) == 0 &&
        detail::get_tail(in, std::move(result), data, statistics, belt, masses);
}

} // namespace orcinus::toolpaths
