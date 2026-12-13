if (async_load[? "id"] == req_id)
{
    show_debug_message("RESPONSE status " + string(async_load[? "status"])
        + ", http " + string(async_load[? "http_status"])
        + ", result: " + string(async_load[? "result"]));
}