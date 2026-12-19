// -----------------------------------------------------------------------------
// PHASE 2 — ASYNC - HTTP EVENT (Other_62.gml)
// -----------------------------------------------------------------------------

// [2.1] Request lookup & stream guard //
var _req_id = async_load[? "id"];
var _idx    = find_request_index(_req_id);
if (_idx == -1) exit;

var _status      = async_load[? "status"]; // less than 0 = error, 0 = complete, greater than 0 = receiving
var _http_status = ds_map_exists(async_load, "http_status") ? async_load[? "http_status"] : -1;

if (_status > 0) exit;

// [2.2] Status evaluation & queue acknowledgement //
var _req = requests[_idx];
array_delete(requests, _idx, 1);

var _is_2xx      = (_status == 0) && (_http_status >= 200) && (_http_status < 300);
var _is_perm_4xx = (_status == 0) && (_http_status >= 400) && (_http_status < 500) && (_http_status != 429);

show_debug_message(
    "Sentry HTTP [" + string(_req_id) + "] event=" + string(_req.event_id)
    + " flush=" + string(_req.is_flush)
    + " status=" + string(_status)
    + " http=" + string(_http_status)
);

if (_req.is_flush && (_is_2xx || _is_perm_4xx))
{
    remove_from_queue(_req.event_id);
}