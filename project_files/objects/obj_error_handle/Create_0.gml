// =============================================================================
// SENTRY CONTROLLER (PHASE-INDEXED)
// =============================================================================
//
// INDEX
//   PHASE 0 — CREATE EVENT (Create_0.gml)
//     [0.0] Constants (SENTRY_DSN, limits, file names, severity macros)
//     [0.1] Controller initialisation
//           [0.1.1] Singleton guard
//           [0.1.2] Globals, state, and in-flight request list
//           [0.1.3] DSN parser
//     [0.2] Helpers
//           [0.2.1] get_timestamp
//           [0.2.2] make_event_id
//           [0.2.3] find_request_index
//           [0.2.4] make_fingerprint
//     [0.3] Breadcrumbs & disk persistence
//           [0.3.1] save_breadcrumbs_to_disk
//           [0.3.2] load_breadcrumbs_from_disk
//           [0.3.3] add_breadcrumb
//     [0.4] Reporting & crash queue
//           [0.4.1] build_sentry_envelope
//           [0.4.2] send_error
//           [0.4.3] read_queue_records
//           [0.4.4] write_queue_records
//           [0.4.5] queue_error_to_disk
//           [0.4.6] remove_from_queue
//           [0.4.7] flush_pending_errors
//     [0.5] Startup flush
//     [0.6] Exception handling
//           [0.6.1] exception_unhandled_handler
//   PHASE 1 — CLEAN UP EVENT (CleanUp_0.gml)
//     [1.1] Singleton cleanup
//   PHASE 2 — ASYNC - HTTP EVENT (Other_62.gml)
//     [2.1] Request lookup & stream guard
//     [2.2] Status evaluation & queue acknowledgement
// =============================================================================

// -----------------------------------------------------------------------------
// PHASE 0 — CREATE EVENT (Create_0.gml)
// -----------------------------------------------------------------------------

// [0.0] Constants //
#macro SENTRY_DSN             "https://e118b1a48b98538caf17db2aeb9182ec@o4507427525361664.ingest.de.sentry.io/4512590398881872"
#macro SENTRY_ENVIRONMENT     "development"
#macro SENTRY_MAX_BREADCRUMBS 50
#macro SENTRY_MAX_EVENTS      25    // Live events per session, and queued reports sent per launch.
#macro SENTRY_MAX_QUEUE       50    // Records kept in the queue file. Oldest dropped first.
#macro SENTRY_MAX_RETRIES     3     // Launches that may try to send one queued report.
#macro SENTRY_CRUMB_FILE      "sentry_breadcrumbs.jsonl"
#macro SENTRY_QUEUE_FILE      "sentry_pending.jsonl"

#macro SENTRY_LEVEL_FATAL     "fatal"
#macro SENTRY_LEVEL_ERROR     "error"
#macro SENTRY_LEVEL_WARNING   "warning"
#macro SENTRY_LEVEL_INFO      "info"
#macro SENTRY_LEVEL_DEBUG     "debug"

#macro SENTRY_DEFAULT_CRUMB_LEVEL SENTRY_LEVEL_INFO
#macro SENTRY_DEFAULT_ERROR_LEVEL SENTRY_LEVEL_ERROR
#macro SENTRY_CRASH_ERROR_LEVEL   SENTRY_LEVEL_FATAL

// [0.1] Controller initialisation //

// [0.1.1] Singleton guard //
if (variable_global_exists("sentry") && instance_exists(global.sentry))
{
    instance_destroy();
    exit;
}

// [0.1.2] Globals, state, and in-flight request list //
global.sentry         = id;
breadcrumbs           = [];
requests              = [];   // Array of { id, event_id, is_flush }
events_sent           = 0;
previous_crash_crumbs = [];

// [0.1.3] DSN parser //
var _dsn          = SENTRY_DSN;
var _scheme_end   = string_pos("://", _dsn);
var _after_scheme = string_delete(_dsn, 1, _scheme_end + 2);
var _at_pos       = string_pos("@", _after_scheme);
var _slash_pos    = string_pos("/", _after_scheme);

sentry_public_key = string_copy(_after_scheme, 1, _at_pos - 1);
sentry_host       = string_copy(_after_scheme, _at_pos + 1, _slash_pos - _at_pos - 1);
sentry_project_id = string_delete(_after_scheme, 1, _slash_pos);

// [0.2] Helpers //

/// @function get_timestamp()
/// @description Returns the current UTC time in seconds since the Unix epoch.
/// @return {Real}
function get_timestamp() // [0.2.1]
{
    var _previous = date_get_timezone();
    date_set_timezone(timezone_utc);
    var _seconds = (date_current_datetime() - date_create_datetime(1970, 1, 1, 0, 0, 0)) * 86400;
    date_set_timezone(_previous);
    return _seconds;
}

/// @function make_event_id()
/// @description Generates a 32-character lowercase hexadecimal Sentry event ID without dashes.
/// @return {String}
function make_event_id() // [0.2.2]
{
    return string_lower(md5_string_utf8(string(get_timer()) + string(current_time) + string(random(1))));
}

/// @function find_request_index(_req_id)
/// @description Finds the index of a pending HTTP request struct in `requests`.
/// @param {Real} _req_id HTTP request handle returned by http_request().
/// @return {Real} Index in `requests`, or -1 if not found.
function find_request_index(_req_id) // [0.2.3]
{
    for (var i = 0; i < array_length(requests); i++)
    {
        if (requests[i].id == _req_id) return i;
    }
    return -1;
}

/// @function make_fingerprint(_ex)
/// @description Computes an MD5 crash fingerprint from the exception message and top stack frame.
/// @param {Any} _ex Exception struct or thrown value.
/// @return {String} Hexadecimal fingerprint digest.
function make_fingerprint(_ex) // [0.2.4]
{
    var _text = string(_ex);

    if (is_struct(_ex))
    {
        _text = variable_struct_exists(_ex, "message") ? string(_ex.message) : string(_ex);

        if (variable_struct_exists(_ex, "stacktrace") && is_array(_ex.stacktrace) && array_length(_ex.stacktrace) > 0)
        {
            _text += "|" + string(_ex.stacktrace[0]);
        }
    }

    return md5_string_utf8(_text);
}

// [0.3] Breadcrumbs & disk persistence //

/// @function save_breadcrumbs_to_disk()
/// @description Overwrites SENTRY_CRUMB_FILE with the current in-memory breadcrumb trail as JSONL.
function save_breadcrumbs_to_disk() // [0.3.1]
{
    try
    {
        var _file = file_text_open_write(SENTRY_CRUMB_FILE);
        if (_file == -1) return;

        for (var i = 0; i < array_length(breadcrumbs); i++)
        {
            file_text_write_string(_file, json_stringify(breadcrumbs[i]));
            file_text_writeln(_file);
        }
        file_text_close(_file);
    }
    catch (_io_ex)
    {
        show_debug_message("Sentry: failed to save breadcrumbs: " + string(_io_ex));
    }
}

/// @function load_breadcrumbs_from_disk()
/// @description Loads persisted breadcrumbs from SENTRY_CRUMB_FILE, skipping corrupt lines and capping to SENTRY_MAX_BREADCRUMBS.
/// @return {Array<Struct>}
function load_breadcrumbs_from_disk() // [0.3.2]
{
    var _loaded = [];
    if (!file_exists(SENTRY_CRUMB_FILE)) return _loaded;

    try
    {
        var _file = file_text_open_read(SENTRY_CRUMB_FILE);
        if (_file == -1) return _loaded;

        while (!file_text_eof(_file))
        {
            var _line = string_trim(file_text_read_string(_file));
            file_text_readln(_file);
            if (_line != "")
            {
                try { array_push(_loaded, json_parse(_line)); }
                catch (_parse_ex) { show_debug_message("Sentry: skipping corrupt crumb: " + string(_parse_ex)); }
            }
        }
        file_text_close(_file);

        while (array_length(_loaded) > SENTRY_MAX_BREADCRUMBS)
        {
            array_delete(_loaded, 0, 1);
        }
    }
    catch (_io_ex)
    {
        show_debug_message("Sentry: failed to load breadcrumbs: " + string(_io_ex));
    }
    return _loaded;
}

/// @function add_breadcrumb(_category, _message, [_level], [_data], [_type], [_persist])
/// @description Appends a breadcrumb to memory and optionally persists it to SENTRY_CRUMB_FILE.
/// @param {String} _category Subsystem or logger name.
/// @param {String} _message Human-readable summary.
/// @param {String} [_level] Severity macro (SENTRY_LEVEL_*).
/// @param {Struct|Undefined} [_data] Optional metadata struct.
/// @param {String} [_type] Sentry breadcrumb type.
/// @param {Bool} [_persist] Whether to append to disk.
function add_breadcrumb(_category, _message, _level = SENTRY_DEFAULT_CRUMB_LEVEL, _data = undefined, _type = "default", _persist = true) // [0.3.3]
{
    var _crumb =
    {
        timestamp : get_timestamp(),
        type      : _type,
        category  : _category,
        message   : _message,
        level     : _level
    };
    if (!is_undefined(_data)) _crumb.data = _data;

    array_push(breadcrumbs, _crumb);
    if (array_length(breadcrumbs) > SENTRY_MAX_BREADCRUMBS) array_delete(breadcrumbs, 0, 1);

    if (_persist)
    {
        try
        {
            var _file = file_text_open_append(SENTRY_CRUMB_FILE);
            if (_file != -1)
            {
                file_text_write_string(_file, json_stringify(_crumb));
                file_text_writeln(_file);
                file_text_close(_file);
            }
            if (array_length(breadcrumbs) >= SENTRY_MAX_BREADCRUMBS) save_breadcrumbs_to_disk();
        }
        catch (_io_ex) { show_debug_message("Sentry: failed to append breadcrumb: " + string(_io_ex)); }
    }
}

// [0.4] Reporting & crash queue //

/// @function build_sentry_envelope(_ex, [_level], [_crumb_trail])
/// @description Builds a Sentry envelope URL, JSONL body, and event ID from an exception.
/// @param {Any} _ex Exception struct or thrown value.
/// @param {String} [_level] Severity macro (SENTRY_LEVEL_*).
/// @param {Array<Struct>|Undefined} [_crumb_trail] Breadcrumb array; defaults to `breadcrumbs`.
/// @return {Struct} Struct with `url`, `body`, and `event_id`.
function build_sentry_envelope(_ex, _level = SENTRY_DEFAULT_ERROR_LEVEL, _crumb_trail = undefined) // [0.4.1]
{
    var _type         = "Thrown";
    var _value        = string(_ex);
    var _long_message = "";
    var _script_name  = "";
    var _frames       = [];

    if (is_struct(_ex))
    {
        _type  = "Error";
        _value = variable_struct_exists(_ex, "message") ? string(_ex.message) : string(_ex);
        if (variable_struct_exists(_ex, "longMessage")) _long_message = string(_ex.longMessage);
        if (variable_struct_exists(_ex, "script"))      _script_name  = string(_ex.script);

        if (variable_struct_exists(_ex, "stacktrace") && is_array(_ex.stacktrace))
        {
            for (var i = array_length(_ex.stacktrace) - 1; i >= 0; i--)
            {
                var _frame = {};
                _frame[$ "function"] = string(_ex.stacktrace[i]);
                array_push(_frames, _frame);
            }
        }
    }

    var _exception = { type: _type, value: _value };
    if (array_length(_frames) > 0) _exception.stacktrace = { frames: _frames };

    var _crumbs = is_undefined(_crumb_trail) ? breadcrumbs : _crumb_trail;

    var _event =
    {
        event_id    : make_event_id(),
        timestamp   : get_timestamp(),
        level       : _level,
        platform    : "other",
        release     : GM_version,
        environment : SENTRY_ENVIRONMENT,
        sdk         : { name: "gml.manual", version: "0.3" },
        extra       :
        {
            room         : room_get_name(room),
            script       : _script_name,
            long_message : _long_message
        },
        breadcrumbs : { values: _crumbs },
        exception   : { values: [_exception] }
    };

    var _body = json_stringify({ event_id: _event.event_id }) + "\n"
              + json_stringify({ type: "event" })             + "\n"
              + json_stringify(_event);

    var _url = $"https://{sentry_host}/api/{sentry_project_id}/envelope/?sentry_key={sentry_public_key}&sentry_version=7";
    return { url: _url, body: _body, event_id: _event.event_id };
}

/// @function send_error(_ex, [_level])
/// @description Immediately dispatches a caught error to Sentry via HTTP POST without queuing.
/// @param {Any} _ex Exception struct or thrown value.
/// @param {String} [_level] Severity macro (SENTRY_LEVEL_*).
function send_error(_ex, _level = SENTRY_DEFAULT_ERROR_LEVEL) // [0.4.2]
{
    try
    {
        if (events_sent >= SENTRY_MAX_EVENTS) return;
        events_sent++;

        var _payload = build_sentry_envelope(_ex, _level, breadcrumbs);
        var _headers = ds_map_create();
        ds_map_add(_headers, "Content-Type", "text/plain");

        var _req_id = http_request(_payload.url, "POST", _headers, _payload.body);
        array_push(requests, { id: _req_id, event_id: _payload.event_id, is_flush: false });
        ds_map_destroy(_headers);
    }
    catch (_report_ex) { show_debug_message("Sentry: send_error failed: " + string(_report_ex)); }
}

/// @function read_queue_records()
/// @description Reads and validates queued crash records from SENTRY_QUEUE_FILE.
/// @return {Array<Struct>}
function read_queue_records() // [0.4.3]
{
    var _items = [];
    if (!file_exists(SENTRY_QUEUE_FILE)) return _items;

    try
    {
        var _file = file_text_open_read(SENTRY_QUEUE_FILE);
        if (_file == -1) return _items;

        while (!file_text_eof(_file))
        {
            var _line = string_trim(file_text_read_string(_file));
            file_text_readln(_file);
            if (_line == "") continue;

            try
            {
                var _parsed = json_parse(_line);

                if (!variable_struct_exists(_parsed, "url") || !variable_struct_exists(_parsed, "body") || !variable_struct_exists(_parsed, "event_id"))
                {
                    show_debug_message("Sentry: skipping incomplete queued report");
                }
                else
                {
                    if (!variable_struct_exists(_parsed, "attempts"))    _parsed.attempts    = 0;
                    if (!variable_struct_exists(_parsed, "fingerprint")) _parsed.fingerprint = "";
                    array_push(_items, _parsed);
                }
            }
            catch (_parse_ex) { show_debug_message("Sentry: skipping corrupt queued report: " + string(_parse_ex)); }
        }
        file_text_close(_file);
    }
    catch (_io_ex) { show_debug_message("Sentry: failed to read queue: " + string(_io_ex)); }

    return _items;
}

/// @function write_queue_records(_records_array)
/// @description Rewrites SENTRY_QUEUE_FILE with up to SENTRY_MAX_QUEUE newest records, or deletes it if empty.
/// @param {Array<Struct>} _records_array Queue records to persist.
function write_queue_records(_records_array) // [0.4.4]
{
    try
    {
        var _total = array_length(_records_array);
        if (_total <= 0)
        {
            if (file_exists(SENTRY_QUEUE_FILE)) file_delete(SENTRY_QUEUE_FILE);
            return;
        }

        var _file = file_text_open_write(SENTRY_QUEUE_FILE);
        if (_file == -1) return;

        for (var i = max(0, _total - SENTRY_MAX_QUEUE); i < _total; i++)
        {
            file_text_write_string(_file, json_stringify(_records_array[i]));
            file_text_writeln(_file);
        }
        file_text_close(_file);
    }
    catch (_io_ex) { show_debug_message("Sentry: failed to rewrite queue: " + string(_io_ex)); }
}

/// @function queue_error_to_disk(_ex, [_level])
/// @description Appends or deduplicates an unhandled crash envelope in SENTRY_QUEUE_FILE.
/// @param {Any} _ex Exception struct or thrown value.
/// @param {String} [_level] Severity macro (SENTRY_LEVEL_*).
function queue_error_to_disk(_ex, _level = SENTRY_CRASH_ERROR_LEVEL) // [0.4.5]
{
    try
    {
        var _fingerprint = make_fingerprint(_ex);
        var _records     = read_queue_records();

        for (var i = 0; i < array_length(_records); i++)
        {
            if (_records[i].fingerprint == _fingerprint)
            {
                var _count = variable_struct_exists(_records[i], "count") ? _records[i].count : 1;
                _records[i].count = _count + 1;
                write_queue_records(_records);
                return;
            }
        }

        var _payload = build_sentry_envelope(_ex, _level, breadcrumbs);

        array_push(_records,
        {
            event_id    : _payload.event_id,
            fingerprint : _fingerprint,
            url         : _payload.url,
            body        : _payload.body,
            attempts    : 0,
            count       : 1
        });

        write_queue_records(_records);
    }
    catch (_write_ex) { show_debug_message("Sentry: failed to queue crash report: " + string(_write_ex)); }
}

/// @function remove_from_queue(_event_id)
/// @description Removes a confirmed or permanently rejected event from SENTRY_QUEUE_FILE.
/// @param {String} _event_id Sentry event ID to remove.
function remove_from_queue(_event_id) // [0.4.6]
{
    var _records   = read_queue_records();
    var _remaining = [];

    for (var i = 0; i < array_length(_records); i++)
    {
        if (_records[i].event_id != _event_id) array_push(_remaining, _records[i]);
    }

    write_queue_records(_remaining);
}

/// @function flush_pending_errors()
/// @description Increments attempt counts (write-ahead) and dispatches queued envelopes up to SENTRY_MAX_EVENTS.
function flush_pending_errors() // [0.4.7]
{
    try
    {
        var _records = read_queue_records();

        var _live = [];
        for (var i = 0; i < array_length(_records); i++)
        {
            if (_records[i].attempts < SENTRY_MAX_RETRIES) array_push(_live, _records[i]);
            else show_debug_message("Sentry: giving up on queued report " + _records[i].event_id);
        }

        var _batch = [];
        for (var i = 0; i < array_length(_live) && array_length(_batch) < SENTRY_MAX_EVENTS; i++)
        {
            _live[i].attempts++;
            array_push(_batch, _live[i]);
        }

        write_queue_records(_live);

        if (array_length(_batch) == 0) return;

        var _headers = ds_map_create();
        ds_map_add(_headers, "Content-Type", "text/plain");

        for (var i = 0; i < array_length(_batch); i++)
        {
            var _req_id = http_request(_batch[i].url, "POST", _headers, _batch[i].body);
            array_push(requests, { id: _req_id, event_id: _batch[i].event_id, is_flush: true });
        }

        ds_map_destroy(_headers);
    }
    catch (_flush_ex) { show_debug_message("Sentry: flush failed: " + string(_flush_ex)); }
}

// [0.5] Startup flush //
previous_crash_crumbs = load_breadcrumbs_from_disk();
flush_pending_errors();

// [0.6] Exception handling //

// [0.6.1] exception_unhandled_handler //
exception_unhandled_handler(function(_ex)
{
    var _is_struct = is_struct(_ex);
    show_debug_message("ERROR: " + (_is_struct ? _ex.message : string(_ex)));

    if (variable_global_exists("sentry") && instance_exists(global.sentry))
    {
        var _crumb_data = { room: room_get_name(room) };
        if (_is_struct && variable_struct_exists(_ex, "script")) _crumb_data.script = string(_ex.script);

        global.sentry.add_breadcrumb("unhandled", "Critical Unhandled Exception", SENTRY_CRASH_ERROR_LEVEL, _crumb_data);
        global.sentry.queue_error_to_disk(_ex, SENTRY_CRASH_ERROR_LEVEL);
    }

    return 0;
});

