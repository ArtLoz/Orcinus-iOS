// The shared adapter routes OrcaSlicer's Boost.Log records to the platform's
// log when the engine starts (install_android_log_sink(), declared in the
// Android version's android_log_sink.hpp). On iOS they go to the unified log,
// subsystem "app.orcinus", category "OrcaSlicer", where Console and
// `log stream` show them.

#include "android_log_sink.hpp"

#include <os/log.h>

#include <mutex>
#include <string>

#include <boost/log/core.hpp>
#include <boost/log/sinks/basic_sink_backend.hpp>
#include <boost/log/sinks/sync_frontend.hpp>
#include <boost/log/trivial.hpp>
#include <boost/smart_ptr/make_shared.hpp>

namespace orcinus::orca {
namespace {

class OSLogBackend final
    : public boost::log::sinks::basic_formatted_sink_backend<char, boost::log::sinks::synchronized_feeding> {
public:
    static void consume(const boost::log::record_view& record, const std::string& message)
    {
        static const os_log_t log = os_log_create("app.orcinus", "OrcaSlicer");
        os_log_with_type(log, type(record), "%{public}s", message.c_str());
    }

private:
    static os_log_type_t type(const boost::log::record_view& record)
    {
        const auto severity = record[boost::log::trivial::severity];
        if (!severity) {
            return OS_LOG_TYPE_INFO;
        }
        switch (*severity) {
        case boost::log::trivial::trace:
        case boost::log::trivial::debug:
            return OS_LOG_TYPE_DEBUG;
        case boost::log::trivial::info:
            return OS_LOG_TYPE_INFO;
        case boost::log::trivial::warning:
            return OS_LOG_TYPE_DEFAULT;
        case boost::log::trivial::error:
            return OS_LOG_TYPE_ERROR;
        case boost::log::trivial::fatal:
            return OS_LOG_TYPE_FAULT;
        }
        return OS_LOG_TYPE_INFO;
    }
};

}  // namespace

void install_android_log_sink()
{
    static std::once_flag installed;
    std::call_once(installed, [] {
        boost::log::core::get()->add_sink(
            boost::make_shared<boost::log::sinks::synchronous_sink<OSLogBackend>>()
        );
    });
}

}  // namespace orcinus::orca
