// RUNS A SERIES OF UNIT TESTS

global.test_pass = 0;
global.test_fail = 0;

// RUNS A SERIES OF UNIT TESTS

// =========================================================================
// SUMMARY
// =========================================================================

show_debug_message("==============================================");
show_debug_message("UNIT TESTS COMPLETE: " + string(global.test_pass) + " passed, " + string(global.test_fail) + " failed.");
show_debug_message("==============================================");

// If execution reaches this point, all unit tests passed successfully
game_end(0);