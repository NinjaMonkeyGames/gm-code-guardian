// =============================================================================
// ERROR CONTROLLER OBJECT (CLEAN UP EVENT) [Phase 4]
// =============================================================================

// Release the global handle if it points at this instance [4.1]
// A duplicate destroyed by the singleton guard also runs this event,
// so only clear the handle when this instance owns it.

if (variable_global_exists("error_controller") && global.error_controller == id)
{
    global.error_controller = undefined;
}
