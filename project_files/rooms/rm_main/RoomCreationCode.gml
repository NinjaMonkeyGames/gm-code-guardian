// =============================================================================
// INITIALISE PROJECT SCRIPT [Phase 1]
// =============================================================================
// 1. Set window caption.
// 2. Unit testing setup.
// 3. Load error controller.
// =============================================================================

// [1] SET WINDOW CAPTION //

window_set_caption("GameMaker Code Guardian v" + GM_version); // Show project name and game version. [1.1]


// [2] UNIT TESTING //

/**
 * @description Enables debug mode and runs unit tests if it detects a CI environment.
 */

// Debug mode is on whenever the CI environment variable is set [2.1]

global.debug_enabled = environment_get_variable("CI") != "";

// Create the unit test object in debug mode only [2.2]

if (global.debug_enabled == true)
{
    global.unit_test = instance_create_layer(0, 0, "lyr_gui", obj_unit_test);
}


// [3] LOAD ERROR CONTROLLER //

/**
 * @description Creates the error controller singleton.
 */

global.error_controller = instance_create_layer(0, 0, "lyr_gui", obj_error_controller); // Create the error controller instance. [3.1]
//global.error_controller1 = instance_create_layer(0, 0, "lyr_gui", obj_error_controller);

//var a = 0, b = 0, c = 0;

//try
//{
    //c = a div b;
//}

//catch( _exception)
//{
//    show_debug_message(_exception.message);
//    show_debug_message(_exception.longMessage);
//    show_debug_message(_exception.script);
//    show_debug_message(_exception.stacktrace);
//}

//finally
//{
//	show_message("caught");
//}

