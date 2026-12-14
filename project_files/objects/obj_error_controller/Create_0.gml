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

exception_unhandled_handler(function(_ex) {
    show_debug_message("ERROR: " + _ex.message);
    show_debug_message("--- Stack trace ---");

    for (var i = 0; i < array_length(_ex.stacktrace); i++) {
        show_debug_message(string(i) + ": " + _ex.stacktrace[i]);
    }
    return 0;
});

try 
{
    risky_function();
} catch (_e) 
{
    show_debug_message(_e.message);
} finally 
{
    game_end(1);
}

