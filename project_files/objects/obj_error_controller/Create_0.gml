// =============================================================================
// ERROR CONTROLLER OVERVIEW
// =============================================================================
//
// CREATE EVENT
//   0   Constants
//       0.1 Sentry endpoint   0.2 Sentry public key
//   1   Controller initialisation
//       1.1 Singleton guard   1.2 State
//   2   Error API
//       2.1 error_report
//
// OTHER EVENTS
//   3   Async HTTP: log the Sentry response
//   4   Clean Up:   release the global handle
// =============================================================================

// Sentry envelope endpoint for this project [0.1]

#macro DSN "https://o4507427525361664.ingest.de.sentry.io/api/4512590398881872/envelope/"

// Sentry public key (safe to ship in client code) [0.2]

#macro SENTRY_KEY "e118b1a48b98538caf17db2aeb9182ec"

// Singleton guard [1.1]
// Triggers if obj_error_controller is created more than once.
// This instance is already counted during its own Create event, so more than one means a duplicate.

if (instance_number(obj_error_controller) > 1)
{
    var _text = "A singleton pattern has been implemented for this object. Please don't call me again! RTFM";

    // Report through the original controller, using this section's id as the error code.
    // This duplicate can't report for itself: error_report isn't defined yet at this point,
    // and its Async HTTP event would never fire once it is destroyed.

    if (variable_global_exists("error_controller") && !is_undefined(global.error_controller) && instance_exists(global.error_controller))
    {
        global.error_controller.error_report(1.1, _text);
    }
		else
    {
        show_debug_message(_text); // No original handle to report through.
    }

    instance_destroy();
    exit;
}

// State [1.2]

req_id = undefined;         // Id of the latest Sentry request, read by the Async HTTP event.

randomize();                // Without this, every run generates the same event ids.

// error_report [2.1]

/**
 @function error_report
 @description Prints an error to the debug console and/or sends it to Sentry as a new event.
 @param {Real}   _error_code     Identifies the code block the error was generated from.
 @param {String} _error_text     Human-readable text describing the issue.
 @param {Bool}   [_log_sentry]   Send the error to sentry.io.
 @param {Bool}   [_print_error]  Print the error to the debug console.
 @returns {Real|Undefined} Id of the Sentry request, or undefined if nothing was sent.
 */
function error_report(_error_code, _error_text, _log_sentry = true, _print_error = true)
{
    if (_print_error) then show_debug_message("ERROR " + string(_error_code) + ": " + _error_text);

    if (!_log_sentry) then return undefined;

    // Sentry silently drops repeated event ids, so every report needs a fresh one.

    var _id = "";

    repeat (32) _id += string_char_at("0123456789abcdef", irandom(15) + 1);

    // An envelope is three JSON lines: envelope header, item header, event payload.
    // json_stringify handles quote and backslash escaping in the error text.

    var _event = { event_id: _id, platform: "other", level: "error", message: _error_text, extra: { error_code: _error_code } };

    var _body = json_stringify({ event_id: _id }) + "\n"
              + json_stringify({ type: "event" }) + "\n"
              + json_stringify(_event) + "\n";

    var _h = ds_map_create();
    _h[? "Content-Type"]  = "application/x-sentry-envelope";
    _h[? "X-Sentry-Auth"] = "Sentry sentry_version=7, sentry_client=gml-guardian/0.1, sentry_key=" + SENTRY_KEY;

    req_id = http_request(DSN, "POST", _h, _body);
    ds_map_destroy(_h);

    return req_id;
}
