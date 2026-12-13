// =============================================================================
// INITIALISE PROJECT SCRIPT [Phase 1]
// =============================================================================
// 1. Set window caption.
// 2. Unit testing setup.
// 3. Load error controller and generate example tile/grid data.
// =============================================================================

// [1] SET WINDOW CAPTION //

window_set_caption("GameMaker Code Gurdian v" + GM_version); // Set window caption text. [1.1]

// [2] UNIT TESTING //

/**
 * @description Runs unit tests if it detects a CI environment.
 */
 
global.debug_enabled = environment_get_variable("CI") != "";   

if (global.debug_enabled == true) 
{
    global.unit_test = instance_create_layer(0, 0, "lyr_gui", obj_unit_test); // [2.1]
}


// [3] LOAD GRID CONTROLLER //

/**
 * @description Loads grid controller object with example tile data.
 */
global.grid_controller = instance_create_layer(0, 0, "lyr_gui", obj_error_controller); // Generate instance of error controller object. [3.1]


// Generate example grid instances [3.3]

//error_controller = new obj_error_controller.grid(,,,,,,,,,,,,_tile_data); // Generate example grid instance (uses constructor defaults).


// Generate unit test object.

if global.debug_enabled == true then global.unit_test = instance_create_layer(0, 0, "lyr_gui", obj_unit_test);