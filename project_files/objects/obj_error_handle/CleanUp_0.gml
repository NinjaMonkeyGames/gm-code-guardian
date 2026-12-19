// -----------------------------------------------------------------------------
// PHASE 1 — CLEAN UP EVENT (CleanUp_0.gml)
// -----------------------------------------------------------------------------

// [1.1] Singleton cleanup //
if (variable_global_exists("sentry") && global.sentry == id)
{
    variable_global_remove("sentry");
}