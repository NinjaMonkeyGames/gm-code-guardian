// [1.1] Singleton cleanup //

// A duplicate removes itself in Create before any state is set up, so it must
// not touch the controller. Only the real controller clears the global.

if (!variable_global_exists("sentry") || global.sentry != id) exit;

global.sentry = noone;   // noone, not undefined, so instance_exists(global.sentry) in the Create guard stays safe