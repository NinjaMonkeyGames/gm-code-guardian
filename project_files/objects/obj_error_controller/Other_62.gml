// =============================================================================
// ERROR CONTROLLER OBJECT (ASYNC - HTTP EVENT) [Phase 6]
// =============================================================================

// Logs the Sentry response for this controller's request [6.1]
// Every HTTP response in the game arrives here, so filter by request id.
// "status" is 1 while the request is in progress and 0 once it has finished.

if (async_load[? "id"] == req_id)
{
    show_debug_message("RESPONSE status " + string(async_load[? "status"])
        + ", http " + string(async_load[? "http_status"])
        + ", result: " + string(async_load[? "result"]));
}
