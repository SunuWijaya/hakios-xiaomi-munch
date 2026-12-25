#include <cassert>
#include <string>
#include "fairplay_api.h"

int main() {
    std::string out;
    assert(fairplay_query_param("/v1/fairplay/import?selector=ABCD1234%3AEF567890&scan=0", "selector", out));
    assert(out == "ABCD1234:EF567890");
    assert(!fairplay_query_param("/v1/fairplay/import", "selector", out));
    assert(fairplay_query_param("/x?scan=0", "scan", out) && out == "0");
    assert(!fairplay_scan_requested("/v1/fairplay/import?selector=A:B&scan=0"));
    assert(fairplay_scan_requested("/v1/fairplay/import?selector=A:B"));
    assert(fairplay_wrap_import("{\"status\":\"ok\"}", "{\"scanned\":2}", true)
           == "{\"import\":{\"status\":\"ok\"},\"scan\":{\"scanned\":2}}");
    assert(fairplay_wrap_import("{\"status\":\"ok\"}", "{\"scanned\":2}", false)
           == "{\"import\":{\"status\":\"ok\"}}");
    assert(fairplay_wrap_import("{\"status\":\"error\"}", "{\"scanned\":2}", false)
           == "{\"import\":{\"status\":\"error\"}}");

    /* Extra helper-contract edge cases. */
    /* Malformed percent escapes must make the lookup fail. */
    assert(!fairplay_query_param("/v1/fairplay/import?selector=ABCD%3", "selector", out));
    assert(!fairplay_query_param("/v1/fairplay/import?selector=ABCD%GG", "selector", out));
    assert(!fairplay_query_param("/v1/fairplay/import?selector=ABCD%", "selector", out));
    /* Extra query parameters before and after the requested key. */
    assert(fairplay_query_param("/x?foo=1&selector=ABCD1234%3AEF567890&scan=0", "selector", out));
    assert(out == "ABCD1234:EF567890");
    assert(fairplay_query_param("/x?foo=1&scan=0&bar=2", "scan", out) && out == "0");
    assert(fairplay_query_param("/x?foo=1&scan=1&bar=2", "scan", out) && out == "1");
    /* Missing value / absent key forms. */
    assert(!fairplay_query_param("/x?selector", "selector", out));
    assert(fairplay_query_param("/x?selector=", "selector", out) && out.empty());
    assert(!fairplay_query_param("/x?scanner=1", "scan", out));
    assert(fairplay_scan_requested("/x?scan=1"));
    assert(fairplay_scan_requested("/x?selector=A:B"));
    return 0;
}
