/// @func sentry_connect(dsn, [send_test_event])
/// @desc Parses a Sentry DSN and prepares the async HTTP client.
/// @param {String} dsn  e.g. "https://abc123@o0.ingest.sentry.io/456"
/// @param {Bool} [send_test_event=false]  Send a test message to verify the connection
/// @returns {Bool} true if the DSN was valid
function sentry_connect(_dsn, _send_test = false) {
    // --- Parse DSN: {scheme}://{public_key}[:secret]@{host}/{path/}{project_id}
    var _scheme_end = string_pos("://", _dsn);
    if (_scheme_end == 0) { show_debug_message("[Sentry] Invalid DSN: missing scheme"); return false; }

    var _scheme = string_copy(_dsn, 1, _scheme_end - 1);
    var _rest   = string_delete(_dsn, 1, _scheme_end + 2);

    var _at = string_pos("@", _rest);
    if (_at == 0) { show_debug_message("[Sentry] Invalid DSN: missing public key"); return false; }

    var _creds = string_copy(_rest, 1, _at - 1);
    _rest = string_delete(_rest, 1, _at);

    // Legacy DSNs may include ":secret"; only the public key is needed
    var _colon = string_pos(":", _creds);
    var _public_key = (_colon > 0) ? string_copy(_creds, 1, _colon - 1) : _creds;

    var _slash = string_pos("/", _rest);
    if (_slash == 0) { show_debug_message("[Sentry] Invalid DSN: missing project id"); return false; }

    var _host = string_copy(_rest, 1, _slash - 1);
    var _path = string_delete(_rest, 1, _slash);

    // Strip trailing slash
    if (string_length(_path) > 0 && string_char_at(_path, string_length(_path)) == "/") {
        _path = string_copy(_path, 1, string_length(_path) - 1);
    }

    // Project id is the last path segment; anything before it is a path prefix
    var _last_slash = 0;
    for (var i = string_length(_path); i >= 1; i--) {
        if (string_char_at(_path, i) == "/") { _last_slash = i; break; }
    }
    var _project_id = string_delete(_path, 1, _last_slash);
    var _prefix     = (_last_slash > 0) ? string_copy(_path, 1, _last_slash) : "";

    if (_public_key == "" || _host == "" || _project_id == "") {
        show_debug_message("[Sentry] Invalid DSN: empty component");
        return false;
    }

    var _client = "gamemaker-sentry/0.1.0";
    var _url = _scheme + "://" + _host + "/" + _prefix + "api/" + _project_id + "/envelope/"
             + "?sentry_version=7&sentry_client=" + _client + "&sentry_key=" + _public_key;

    // Clean up a previous connection if reconnecting
    if (variable_global_exists("sentry") && ds_exists(global.sentry.pending, ds_type_map)) {
        ds_map_destroy(global.sentry.pending);
    }

    global.sentry = {
        dsn: _dsn,
        url: _url,
        public_key: _public_key,
        project_id: _project_id,
        host: _host,
        client: _client,
        release: "",
        environment: "production",
        pending: ds_map_create(),   // request id -> event id
        connected: true
    };

    show_debug_message("[Sentry] Configured for project " + _project_id + " @ " + _host);

    if (_send_test) {
        sentry_capture_message("Sentry connection test from GameMaker", "info");
    }
    return true;
}

/// @func sentry_capture_message(message, [level])
/// @param {String} message
/// @param {String} [level="error"]  fatal, error, warning, info, debug
/// @returns {Real} The HTTP request id, or -1 if not connected
function sentry_capture_message(_message, _level = "error") {
    if (!variable_global_exists("sentry") || !global.sentry.connected) return -1;

    var _event_id = __sentry_uuid();

    var _event = {
        event_id: _event_id,
        timestamp: __sentry_unix_time(),
        platform: "other",
        level: _level,
        message: { formatted: _message },
        environment: global.sentry.environment,
        sdk: { name: "gamemaker-sentry", version: "0.1.0" },
        contexts: {
            os: { name: string(os_type) },
            runtime: { name: "GameMaker", version: GM_runtime_version }
        }
    };
    if (global.sentry.release != "") _event.release = global.sentry.release;

    // Envelope = header \n item header \n payload
    var _body = json_stringify({ event_id: _event_id, dsn: global.sentry.dsn })
              + "\n" + json_stringify({ type: "event" })
              + "\n" + json_stringify(_event);

    var _headers = ds_map_create();
    ds_map_add(_headers, "Content-Type", "application/x-sentry-envelope");

    var _req = http_request(global.sentry.url, "POST", _headers, _body);
    ds_map_destroy(_headers);

    if (_req >= 0) ds_map_add(global.sentry.pending, _req, _event_id);
    return _req;
}

/// @func sentry_async_http()
/// @desc Call this from an object's Async - HTTP event.
/// @returns {Bool} true if the response belonged to Sentry
function sentry_async_http() {
    if (!variable_global_exists("sentry")) return false;

    var _id = async_load[? "id"];
    if (!ds_map_exists(global.sentry.pending, _id)) return false;

    var _status = async_load[? "status"];
    if (_status == 1) return true; // still downloading

    var _event_id = global.sentry.pending[? _id];
    ds_map_delete(global.sentry.pending, _id);

    if (_status == 0) {
        var _code = async_load[? "http_status"];
        if (_code == 200) {
            show_debug_message("[Sentry] Event delivered: " + _event_id);
        } else {
            show_debug_message("[Sentry] Rejected (HTTP " + string(_code) + "): " + string(async_load[? "result"]));
        }
    } else {
        show_debug_message("[Sentry] Network error, status " + string(_status));
    }
    return true;
}

/// @func sentry_disconnect()
function sentry_disconnect() {
    if (variable_global_exists("sentry")) {
        ds_map_destroy(global.sentry.pending);
        global.sentry.connected = false;
    }
}

// ---------- helpers ----------

function __sentry_uuid() {
    var _hex = "0123456789abcdef";
    var _s = "";
    repeat (32) _s += string_char_at(_hex, irandom(15) + 1);
    return _s;
}

function __sentry_unix_time() {
    var _old = date_get_timezone();
    date_set_timezone(timezone_utc);
    var _t = (date_current_datetime() - date_create_datetime(1970, 1, 1, 0, 0, 0)) * 86400;
    date_set_timezone(_old);
    return _t;
}