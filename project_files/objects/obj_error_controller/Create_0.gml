// =============================================================================
// ERROR CONTROLLER OVERVIEW
// =============================================================================
//
// CREATE EVENT
//   1   Controller initialisation
//       1.1 Singleton guard (paired with Cleanup 4.1)   1.2 Globals
//   2   Exception handling
//       2.1 Unhandled exception handler
//           2.1a Log the message   2.1b Log the stack trace
//           2.1c Reporting hook    2.1d Return value
//   3   Validation
//       3.1 Schemas
//           3.1a Scalar rules (string, real, bool)
//           3.1b Whitelist and asset rules
//           3.1c Array rule      3.1d Struct rule
//           3.1e ds_list rule    3.1f ds_map rule
//       3.2 validate
//           3.2a Schema lookup   3.2b Argument count check
//           3.2c Rule loop
//       3.3 validate_value
//           3.3a string      3.3b real        3.3c bool
//           3.3d whitelist   3.3e asset       3.3f array
//           3.3g struct      3.3h ds_list     3.3i ds_map
//           3.3j default (unknown rule type)
//       3.4 Example function
//       3.5 Test code
//           3.5a Array   3.5b Struct   3.5c ds_list
//           3.5d ds_map  3.5e Call the example function
//
// OTHER EVENTS
//   4   Cleanup: 4.1 release the global handle (only if this instance owns it)
//
// TAG KEY
//   [n]      Stage            [n.n]    Section
//   [n.na]   Sub-section      [n.na.n] Step inside a sub-section
// =============================================================================


// [1] CONTROLLER INITIALISATION //

/**
 * @description Enforces a single controller instance and sets up globals.
 */

// Singleton guard [1.1]
// A rejected duplicate still fires its Cleanup event, which is why Cleanup
// only clears the handle when global.error_controller == id [4.1].

if (variable_global_exists("error_controller") && instance_exists(global.error_controller))
{
    show_debug_message("A singleton pattern has been implemented for this object. Please don't call me again! RTFM");
    instance_destroy();
    exit;
}

// Globals [1.2]

global.error_controller = id;   // Required by the singleton guard.
global.schemas          = {};   // Registered validation schemas, keyed by function name.


// [2] EXCEPTION HANDLING //

/**
 * @description Catches any exception that is not handled by a try/catch.
 */

// Unhandled exception handler [2.1]

exception_unhandled_handler(function(_ex)
{
    // Log the message [2.1a]

    show_debug_message("ERROR: " + _ex.message);

    // Log the stack trace, one frame per line [2.1b]

    show_debug_message("--- Stack trace ---");

    for (var i = 0; i < array_length(_ex.stacktrace); i++)
    {
        show_debug_message(string(i) + ": " + _ex.stacktrace[i]);
    }

    // Reporting hook (disabled) [2.1c]

    //sentry_send_error(_ex);

    // Return value [2.1d]

    return 0;
});


// [3] VALIDATION //

/**
 * @description Schema-based argument validation. Schemas are registered in
 * global.schemas, validate() walks the rules, validate_value() checks one value.
 */

// Schemas [3.1]
// One schema per function: an array of rules, one rule per argument, matched by position.

global.schemas[$ "example"] =
[
    // Scalar rules [3.1a]

    { type: "string", minlen: 1, maxlen: 1 },
    { type: "real", int: true, min: 0, max: 9 },
    { type: "bool" },

    // Whitelist and asset rules [3.1b]

    { type: "whitelist", allowed: [0, 90, "auto", true] },
    { type: "asset", kind: "object" },

    // Array rule [3.1c]
    // Each slot has its own type and bounds.

    { type: "array", minlen: 1, maxlen: 4, positions: 
	[
        { type: "real", int: true, min: 0, max: 10 },
        { type: "string", minlen: 1, maxlen: 5 },
        { type: "bool" }
    ]},

    // Struct rule [3.1d]
    // Each field has its own type and bounds.

    { type: "struct", fields:
    {
        a: { type: "real", min: 0, max: 100 },
        b: { type: "string", minlen: 1, maxlen: 20 },
        c: { type: "bool" }
    }},

    // ds_list rule [3.1e]
    // Each entry has its own type and bounds.

    { type: "ds_list", minlen: 1, maxlen: 3, positions:
    [
        { type: "real", min: 0, max: 10 },
        { type: "string", minlen: 1, maxlen: 5 },
        { type: "string", minlen: 1, maxlen: 5 }
    ]},

    // ds_map rule [3.1f]
    // Each key has its own type and bounds.

    { type: "ds_map", minlen: 1, maxlen: 10, fields:
    {
        key: { type: "real", min: 0, max: 100 }
    }}
];

// validate [3.2]

/// @function validate(_function_name, _args)
/// @description Looks up the schema registered under _function_name and checks each argument against it. Throws on the first failure. Never alters values.
/// @param {String} _function_name  Name the schema is registered under. Also used in error messages.
/// @param {Array}  _args   The values to check, in the same order as the schema's rules.

function validate(_function_name, _args)
{
    // Schema lookup [3.2a]

    if (!variable_struct_exists(global.schemas, _function_name))
    {
        throw $"{_function_name}: no schema registered under this name";
    }

    var _rules = global.schemas[$ _function_name];

    // Argument count check [3.2b]
    // Fewer arguments than rules is allowed (missing ones are checked as undefined).

    if (array_length(_args) > array_length(_rules))
    {
        throw $"{_function_name}: got {array_length(_args)} arguments but only {array_length(_rules)} rules";
    }

    // Rule loop [3.2c]

    for (var i = 0; i < array_length(_rules); i++)
    {
        var _value = (i < array_length(_args)) ? _args[i] : undefined;
        validate_value(_value, _rules[i], $"{_function_name} arg {i}");
    }
}

// validate_value [3.3]

/// @function validate_value(_value, _rule, _label)
/// @description Checks one value against one rule. Throws on failure.
/// @param {Any}    _value  The value to check.
/// @param {Struct} _rule   The rule to check it against.
/// @param {String} _label  Path to the value, used in error messages.

function validate_value(_value, _rule, _label)
{
    switch (_rule.type)
    {
        // string [3.3a]
        case "string":

            // Type check [3.3a.1]
            if (!is_string(_value)) throw $"{_label}: expected a string, got {typeof(_value)}";

            // Length bounds [3.3a.2]
            if (variable_struct_exists(_rule, "minlen") && string_length(_value) < _rule.minlen) throw $"{_label}: string shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && string_length(_value) > _rule.maxlen) throw $"{_label}: string longer than {_rule.maxlen}";

        break;

        // real [3.3b]
        case "real":

            // Type check, NaN rejected [3.3b.1]
            if (!is_real(_value) || is_nan(_value)) throw $"{_label}: expected a real number, got {typeof(_value)}";

            // Integer check [3.3b.2]
            if (_rule[$ "int"] == true && _value != floor(_value)) throw $"{_label}: expected an integer, got {_value}";

            // Range bounds [3.3b.3]
            if (variable_struct_exists(_rule, "min") && _value < _rule.min) throw $"{_label}: {_value} is below min {_rule.min}";
            if (variable_struct_exists(_rule, "max") && _value > _rule.max) throw $"{_label}: {_value} is above max {_rule.max}";

        break;

        // bool [3.3c]
        case "bool":

            // Type check [3.3c.1]
            if (!is_bool(_value)) throw $"{_label}: expected a bool, got {typeof(_value)}";

        break;

        // whitelist [3.3d]
        case "whitelist":

            // Search the allowed values [3.3d.1]
            var _found = false;

            for (var i = 0; i < array_length(_rule.allowed); i++)
            {
                // strict: type and value must both match, so 1 does not match true
                if (typeof(_value) == typeof(_rule.allowed[i]) && _value == _rule.allowed[i])
                {
                    _found = true;
                    break;
                }
            }

            // Reject if not found [3.3d.2]
            if (!_found) throw $"{_label}: '{_value}' is not an allowed value";

        break;

        // asset [3.3e]
        case "asset":

            // Type check [3.3e.1]
            if (typeof(_value) != "ref") throw $"{_label}: expected an asset reference, got {typeof(_value)}";

            // Kind check [3.3e.2]
            if (variable_struct_exists(_rule, "kind"))
            {
                var _ok = false;

                // Existence check per asset kind [3.3e.3]
                switch (_rule.kind)
                {
                    case "sprite":     _ok = sprite_exists(_value);     break;
                    case "sound":      _ok = audio_exists(_value);      break;
                    case "object":     _ok = object_exists(_value);     break;
                    case "room":       _ok = room_exists(_value);       break;
                    case "font":       _ok = font_exists(_value);       break;
                    case "path":       _ok = path_exists(_value);       break;
                    case "script":     _ok = script_exists(_value);     break;
                    case "timeline":   _ok = timeline_exists(_value);   break;
                    case "sequence":   _ok = sequence_exists(_value);   break;
                    case "animcurve":  _ok = animcurve_exists(_value);  break;

                    default:
                        // Deliberately unsupported: tileset, shader, particle (no reliable exists check).
                        throw $"{_label}: unknown asset kind '{_rule.kind}'";
                }

                // Reject if the asset does not exist [3.3e.4]
                if (!_ok) throw $"{_label}: not a valid {_rule.kind}";
            }

        break;

        // array [3.3f]
        case "array":

            // Type check [3.3f.1]
            if (!is_array(_value)) throw $"{_label}: expected an array, got {typeof(_value)}";

            // Length bounds [3.3f.2]
            if (variable_struct_exists(_rule, "minlen") && array_length(_value) < _rule.minlen) throw $"{_label}: array shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && array_length(_value) > _rule.maxlen) throw $"{_label}: array longer than {_rule.maxlen}";

            // items: one rule applied to every element [3.3f.3]
            if (variable_struct_exists(_rule, "items"))
            {
                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.items, $"{_label}[{i}]");
                }
            }

            // positions: one rule per index [3.3f.4]
            if (variable_struct_exists(_rule, "positions"))
            {
                if (array_length(_value) != array_length(_rule.positions)) throw $"{_label}: expected {array_length(_rule.positions)} elements, got {array_length(_value)}";

                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.positions[i], $"{_label}[{i}]");
                }
            }

        break;

        // struct [3.3g]
        case "struct":

            // Type check [3.3g.1]
            if (!is_struct(_value)) throw $"{_label}: expected a struct, got {typeof(_value)}";

            // fields: one rule per field, all required [3.3g.2]
            if (variable_struct_exists(_rule, "fields"))
            {
                var _names = struct_get_names(_rule.fields);

                for (var i = 0; i < array_length(_names); i++)
                {
                    var _field = _names[i];

                    if (!variable_struct_exists(_value, _field)) throw $"{_label}.{_field}: missing field";

                    validate_value(_value[$ _field], _rule.fields[$ _field], $"{_label}.{_field}");
                }
            }

        break;

        // ds_list [3.3h]
        case "ds_list":

            // Existence check [3.3h.1]
            if (typeof(_value) != "ref" || !ds_exists(_value, ds_type_list)) throw $"{_label}: not a valid ds_list";

            // Size bounds [3.3h.2]
            if (variable_struct_exists(_rule, "minlen") && ds_list_size(_value) < _rule.minlen) throw $"{_label}: list shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && ds_list_size(_value) > _rule.maxlen) throw $"{_label}: list longer than {_rule.maxlen}";

            // positions: one rule per index [3.3h.3]
            if (variable_struct_exists(_rule, "positions"))
            {
                if (ds_list_size(_value) != array_length(_rule.positions)) throw $"{_label}: expected {array_length(_rule.positions)} entries, got {ds_list_size(_value)}";

                for (var i = 0; i < ds_list_size(_value); i++)
                {
                    validate_value(ds_list_find_value(_value, i), _rule.positions[i], $"{_label}[{i}]");
                }
            }

        break;

        // ds_map [3.3i]
        case "ds_map":

            // Existence check [3.3i.1]
            if (typeof(_value) != "ref" || !ds_exists(_value, ds_type_map)) throw $"{_label}: not a valid ds_map";

            // Size bounds [3.3i.2]
            if (variable_struct_exists(_rule, "minlen") && ds_map_size(_value) < _rule.minlen) throw $"{_label}: map smaller than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && ds_map_size(_value) > _rule.maxlen) throw $"{_label}: map larger than {_rule.maxlen}";

            // fields: one rule per key, all required [3.3i.3]
            if (variable_struct_exists(_rule, "fields"))
            {
                var _keys = struct_get_names(_rule.fields);

                for (var i = 0; i < array_length(_keys); i++)
                {
                    var _key = _keys[i];

                    if (!ds_map_exists(_value, _key)) throw $"{_label}.{_key}: missing key";

                    validate_value(ds_map_find_value(_value, _key), _rule.fields[$ _key], $"{_label}.{_key}");
                }
            }

        break;

        // default: unknown rule type [3.3j]
        default:

            throw $"{_label}: unknown rule type '{_rule.type}'";
    }
}

// Example function [3.4]
// Shows the intended pattern: validate the arguments first, then run the body.

function example(_letter, _number, _bool, _whitelist, _asset, _array, _struct, _list, _map)
{
    validate("example", [_letter, _number, _bool, _whitelist, _asset, _array, _struct, _list, _map]);
}

// Test code [3.5]
// Builds a valid set of arguments, so the call at [3.5e] should pass.

// Array [3.5a]

array[0] = 1;
array[1] = "1";
array[2] = true;

// Struct [3.5b]

struct =
{
    a : 1,
    b : "1",
    c : true
};

// ds_list [3.5c]

list = ds_list_create();
ds_list_add(list, 1);
ds_list_add(list, "1");
ds_list_add(list, "true");

// ds_map [3.5d]

map = ds_map_create();
ds_map_add(map, "key", 0);   // Remove this line to see the empty-map failure.

// Call the example function [3.5e]

example("A", 0, true, 90, obj_unit_test, array, struct, list, map);