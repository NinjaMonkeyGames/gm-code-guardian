/// Create Event

randomize(); // Without this, irandom gives the same IDs every run

// --- Config ---
sentry_key = "e118b1a48b98538caf17db2aeb9182ec";
sentry_dsn = "https://o4507427525361664.ingest.de.sentry.io/api/4512590398881872/envelope/";

// --- Generate a unique 32-char hex event ID ---
sentry_event_id = function()
{
    var _hex = "0123456789abcdef";
    var _s = "";
    repeat (32) _s += string_char_at(_hex, irandom(15) + 1);
    return _s;
}

// --- Send a message event to Sentry ---
sentry_send_message = function(_message, _level)
{
    var _id = sentry_event_id();
    var _ts = floor((date_current_datetime() - 25569) * 86400); // Unix timestamp

    var _body = "{\"event_id\":\"" + _id + "\"}\n"
              + "{\"type\":\"event\"}\n"
              + "{\"event_id\":\"" + _id + "\","
              + "\"timestamp\":" + string(_ts) + ","
              + "\"platform\":\"other\","
              + "\"level\":\"" + _level + "\","
              + "\"message\":\"" + _message + "\"}\n";

    var _h = ds_map_create();
    _h[? "Content-Type"]  = "application/x-sentry-envelope";
    _h[? "X-Sentry-Auth"] = "Sentry sentry_version=7, sentry_client=gml-test/0.1, sentry_key=" + sentry_key;

    var _req = http_request(sentry_dsn, "POST", _h, _body);
    ds_map_destroy(_h);

    show_debug_message("REQUEST SENT, id " + string(_req) + ", event_id " + _id);
    return _req;
}

// --- Send the test event ---
req_id = sentry_send_message("GML connection test", "info");

// --- Error test functions ---
function err_test_level_3()
{
    var _list = [1, 2, 3];
    return _list[10];              // Out of range: throws a GML exception.
}

function err_test_level_2() { return err_test_level_3(); }
function err_test_level_1() { return err_test_level_2(); }