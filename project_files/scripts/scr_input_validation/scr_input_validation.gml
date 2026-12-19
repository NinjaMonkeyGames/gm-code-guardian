// =============================================================================
// INPUT VALIDATION OVERVIEW
// =============================================================================
//
// Schema-based argument validation for functions. Top-level code in this
// script runs once at game start, before the first room. Functions declared
// here are global and callable from any object or script.
//
// 1   Initialisation
//     1.1 Schema storage (lazy, safe regardless of script load order)
// 2   Exception logging
//     2.1 Unhandled exception handler (logs the throws raised by validate)
//         2.1a Log the message   2.1b Log the stack trace
//         2.1c Reporting hook    2.1d Return value
// 3   Validation
//     3.1 schema_register
//     3.2 validate
//         3.2a Schema lookup   3.2b Argument count check
//         3.2c Rule loop       3.2d After hook (cross-argument checks)
//     3.3 validate_value
//         3.3a nullable        3.3b string      3.3c real
//         3.3d bool            3.3e colour      3.3f whitelist
//         3.3g asset           3.3h array       3.3i struct
//         3.3j ds_list         3.3k ds_map      3.3l custom
//         3.3m default (unknown rule type)
//         3.3n check callback (runs after the built-in checks)
// 4   Example function and its schema
//     4.1 Schema registration
//     4.2 Example function
// 5   Test code
//     5.1 validate_test (call manually, e.g. from a test object)
//         5.1a Array   5.1b Struct   5.1c ds_list   5.1d ds_map
//         5.1e Tilemap 5.1f Call the example function   5.1g Cleanup
//
// RULE REFERENCE
//   Any rule        nullable: true      undefined is accepted (skips all checks)
//   Any rule        check(_value, _label)   extra check that runs after the
//                                       built-in checks pass. Throws on failure.
//   string          minlen, maxlen
//   real            int, min, max, min_exclusive, max_exclusive
//   bool            (no options)
//   colour          (whole number 0 to 16777215)
//   whitelist       allowed: [...]      strict match on type and value
//   asset           kind, allow_none    allow_none accepts -1 and noone
//   array           minlen, maxlen, items, positions
//   struct          fields, strict      strict rejects fields not in "fields"
//   ds_list         minlen, maxlen, positions
//   ds_map          minlen, maxlen, fields
//   custom          check (required)    no built-in checks, only the callback
//
// SCHEMA OPTIONS
//   schema_register(name, rules, after)
//   after(_args, _function_name) runs once every per-argument rule has passed.
//   _args is padded with undefined up to the rule count. Throws on failure.
//
// TAG KEY
//   [n]      Stage            [n.n]    Section
//   [n.na]   Sub-section      [n.na.n] Step inside a sub-section
//
// REMOVED FROM THE CREATE EVENT VERSION
//   - Singleton guard and Cleanup event: a script has no instance, and
//     top-level code only runs once, so duplicates cannot occur.
// =============================================================================


// [1] INITIALISATION //

// Schema storage [1.1]
// Registered validation schemas, keyed by function name. Created lazily by
// schema_register [3.1], so scripts that register schemas at the top level
// work no matter which script runs first. This guard covers the case where
// validate() runs before anything has registered.

if (!variable_global_exists("schemas")) global.schemas = {};


// [3] VALIDATION //

/**
 * @description Schema-based argument validation. Schemas are registered with
 * schema_register(), validate() walks the rules, validate_value() checks one value.
 */

// schema_register [3.1]

/// @function schema_register(_function_name, _rules, [_after])
/// @description Registers a validation schema: an array of rules, one rule per argument, matched by position. Creates the schema store if it does not exist yet.
/// @param {String}   _function_name  Name the schema is registered under.
/// @param {Array}    _rules          One rule struct per argument.
/// @param {Function} [_after]        Optional cross-argument check: function(_args, _function_name). Runs after every per-argument rule has passed. Throws on failure.

function schema_register(_function_name, _rules, _after = undefined)
{
    if (!variable_global_exists("schemas")) global.schemas = {};

    global.schemas[$ _function_name] = { rules: _rules, after: _after };
}

// validate [3.2]

/// @function validate(_function_name, _args)
/// @description Looks up the schema registered under _function_name and checks each argument against it. Throws on the first failure. Never alters values.
/// @param {String} _function_name  Name the schema is registered under. Also used in error messages.
/// @param {Array}  _args   The values to check, in the same order as the schema's rules.

function validate(_function_name, _args)
{
    // Schema lookup [3.2a]

    if (!variable_global_exists("schemas") || !variable_struct_exists(global.schemas, _function_name))
    {
        throw $"{_function_name}: no schema registered under this name";
    }

    var _schema = global.schemas[$ _function_name];
    var _rules  = _schema.rules;

    // Argument count check [3.2b]
    // Fewer arguments than rules is allowed (missing ones are checked as undefined).

    if (array_length(_args) > array_length(_rules))
    {
        throw $"{_function_name}: got {array_length(_args)} arguments but only {array_length(_rules)} rules";
    }

    // Rule loop [3.2c]
    // _padded mirrors _args but is always as long as the rule list, so the
    // after hook can index any argument safely.

    var _padded = array_create(array_length(_rules), undefined);

    for (var i = 0; i < array_length(_rules); i++)
    {
        var _value = (i < array_length(_args)) ? _args[i] : undefined;
        _padded[i] = _value;
        validate_value(_value, _rules[i], $"{_function_name} arg {i}");
    }

    // After hook [3.2d]
    // Cross-argument checks. Every argument has already passed its own rule here.

    if (!is_undefined(_schema.after)) _schema.after(_padded, _function_name);
}

// validate_value [3.3]

/// @function validate_value(_value, _rule, _label)
/// @description Checks one value against one rule. Throws on failure.
/// @param {Any}    _value  The value to check.
/// @param {Struct} _rule   The rule to check it against.
/// @param {String} _label  Path to the value, used in error messages.

function validate_value(_value, _rule, _label)
{
    // nullable [3.3a]
    // A nullable rule accepts undefined and skips every other check. In structs
    // and ds_maps this also makes the field or key optional.

    if (_rule[$ "nullable"] == true && is_undefined(_value)) return;

    switch (_rule.type)
    {
        // string [3.3b]
        case "string":

            // Type check [3.3b.1]
            if (!is_string(_value)) throw $"{_label}: expected a string, got {typeof(_value)}";

            // Length bounds [3.3b.2]
            if (variable_struct_exists(_rule, "minlen") && string_length(_value) < _rule.minlen) throw $"{_label}: string shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && string_length(_value) > _rule.maxlen) throw $"{_label}: string longer than {_rule.maxlen}";

        break;

        // real [3.3c]
        case "real":

            // Type check, NaN rejected [3.3c.1]
            if (!is_real(_value) || is_nan(_value)) throw $"{_label}: expected a real number, got {typeof(_value)}";

            // Integer check [3.3c.2]
            if (_rule[$ "int"] == true && _value != floor(_value)) throw $"{_label}: expected an integer, got {_value}";

            // Inclusive range bounds [3.3c.3]
            if (variable_struct_exists(_rule, "min") && _value < _rule.min) throw $"{_label}: {_value} is below min {_rule.min}";
            if (variable_struct_exists(_rule, "max") && _value > _rule.max) throw $"{_label}: {_value} is above max {_rule.max}";

            // Exclusive range bounds [3.3c.4]
            if (variable_struct_exists(_rule, "min_exclusive") && _value <= _rule.min_exclusive) throw $"{_label}: {_value} must be greater than {_rule.min_exclusive}";
            if (variable_struct_exists(_rule, "max_exclusive") && _value >= _rule.max_exclusive) throw $"{_label}: {_value} must be less than {_rule.max_exclusive}";

        break;

        // bool [3.3d]
        case "bool":

            // Type check [3.3d.1]
            if (!is_bool(_value)) throw $"{_label}: expected a bool, got {typeof(_value)}";

        break;

        // colour [3.3e]
        case "colour":

            // Type check, NaN rejected [3.3e.1]
            if (!is_real(_value) || is_nan(_value)) throw $"{_label}: expected a colour, got {typeof(_value)}";

            // Whole number in the valid colour range (c_white = 16777215) [3.3e.2]
            if (_value != floor(_value) || _value < 0 || _value > 16777215) throw $"{_label}: {_value} is not a valid colour";

        break;

        // whitelist [3.3f]
        case "whitelist":

            // Search the allowed values [3.3f.1]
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

            // Reject if not found [3.3f.2]
            if (!_found) throw $"{_label}: '{_value}' is not an allowed value";

        break;

        // asset [3.3g]
        case "asset":

            // None sentinel [3.3g.1]
            // With allow_none, -1 and noone pass without any further checks,
            // including any check callback.
            // These are plain reals, not asset references, so they must be
            // caught before the type check.

            if (_rule[$ "allow_none"] == true && is_real(_value) && (_value == -1 || _value == noone)) return;

            // Type check [3.3g.2]
            if (typeof(_value) != "ref") throw $"{_label}: expected an asset reference, got {typeof(_value)}";

            // Kind check [3.3g.3]
            if (variable_struct_exists(_rule, "kind"))
            {
                var _ok = false;

                // Existence check per asset kind [3.3g.4]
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

                // Reject if the asset does not exist [3.3g.5]
                if (!_ok) throw $"{_label}: not a valid {_rule.kind}";
            }

        break;

        // array [3.3h]
        case "array":

            // Type check [3.3h.1]
            if (!is_array(_value)) throw $"{_label}: expected an array, got {typeof(_value)}";

            // Length bounds [3.3h.2]
            if (variable_struct_exists(_rule, "minlen") && array_length(_value) < _rule.minlen) throw $"{_label}: array shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && array_length(_value) > _rule.maxlen) throw $"{_label}: array longer than {_rule.maxlen}";

            // items: one rule applied to every element [3.3h.3]
            if (variable_struct_exists(_rule, "items"))
            {
                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.items, $"{_label}[{i}]");
                }
            }

            // positions: one rule per index [3.3h.4]
            if (variable_struct_exists(_rule, "positions"))
            {
                if (array_length(_value) != array_length(_rule.positions)) throw $"{_label}: expected {array_length(_rule.positions)} elements, got {array_length(_value)}";

                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.positions[i], $"{_label}[{i}]");
                }
            }

        break;

        // struct [3.3i]
        case "struct":

            // Type check [3.3i.1]
            if (!is_struct(_value)) throw $"{_label}: expected a struct, got {typeof(_value)}";

            // fields: one rule per field [3.3i.2]
            // A field is required unless its rule is nullable. A missing nullable
            // field reads as undefined and passes the nullable check.
            if (variable_struct_exists(_rule, "fields"))
            {
                var _names = struct_get_names(_rule.fields);

                for (var i = 0; i < array_length(_names); i++)
                {
                    var _field      = _names[i];
                    var _field_rule = _rule.fields[$ _field];

                    if (!variable_struct_exists(_value, _field) && _field_rule[$ "nullable"] != true) throw $"{_label}.{_field}: missing field";

                    validate_value(_value[$ _field], _field_rule, $"{_label}.{_field}");
                }
            }

            // strict: reject fields that the rule does not list [3.3i.3]
            // Catches typos in optional fields, which would otherwise be ignored.
            if (_rule[$ "strict"] == true)
            {
                var _given    = struct_get_names(_value);
                var _declared = _rule[$ "fields"];

                for (var i = 0; i < array_length(_given); i++)
                {
                    if (is_undefined(_declared) || !variable_struct_exists(_declared, _given[i])) throw $"{_label}.{_given[i]}: unexpected field";
                }
            }

        break;

        // ds_list [3.3j]
        case "ds_list":

            // Existence check [3.3j.1]
            if (typeof(_value) != "ref" || !ds_exists(_value, ds_type_list)) throw $"{_label}: not a valid ds_list";

            // Size bounds [3.3j.2]
            if (variable_struct_exists(_rule, "minlen") && ds_list_size(_value) < _rule.minlen) throw $"{_label}: list shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && ds_list_size(_value) > _rule.maxlen) throw $"{_label}: list longer than {_rule.maxlen}";

            // positions: one rule per index [3.3j.3]
            if (variable_struct_exists(_rule, "positions"))
            {
                if (ds_list_size(_value) != array_length(_rule.positions)) throw $"{_label}: expected {array_length(_rule.positions)} entries, got {ds_list_size(_value)}";

                for (var i = 0; i < ds_list_size(_value); i++)
                {
                    validate_value(ds_list_find_value(_value, i), _rule.positions[i], $"{_label}[{i}]");
                }
            }

        break;

        // ds_map [3.3k]
        case "ds_map":

            // Existence check [3.3k.1]
            if (typeof(_value) != "ref" || !ds_exists(_value, ds_type_map)) throw $"{_label}: not a valid ds_map";

            // Size bounds [3.3k.2]
            if (variable_struct_exists(_rule, "minlen") && ds_map_size(_value) < _rule.minlen) throw $"{_label}: map smaller than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && ds_map_size(_value) > _rule.maxlen) throw $"{_label}: map larger than {_rule.maxlen}";

            // fields: one rule per key [3.3k.3]
            // A key is required unless its rule is nullable. A missing nullable
            // key reads as undefined and passes the nullable check.
            if (variable_struct_exists(_rule, "fields"))
            {
                var _keys = struct_get_names(_rule.fields);

                for (var i = 0; i < array_length(_keys); i++)
                {
                    var _key      = _keys[i];
                    var _key_rule = _rule.fields[$ _key];

                    if (!ds_map_exists(_value, _key) && _key_rule[$ "nullable"] != true) throw $"{_label}.{_key}: missing key";

                    validate_value(ds_map_find_value(_value, _key), _key_rule, $"{_label}.{_key}");
                }
            }

        break;

        // custom [3.3l]
        // No built-in checks. This rule exists only to carry a check callback,
        // which runs after the switch [3.3n].
        case "custom":

            // The callback is required [3.3l.1]
            if (!is_callable(_rule[$ "check"])) throw $"{_label}: custom rule has no check function";

        break;

        // default: unknown rule type [3.3m]
        default:

            throw $"{_label}: unknown rule type '{_rule.type}'";
    }

    // check callback [3.3n]
    // Any rule may carry a check(_value, _label) callback. It runs after the
    // built-in checks have passed, so the value already has the right type and
    // fields. Use it for checks that look at the value as a whole, such as a
    // struct field that depends on a sibling field. Throws on failure.

    if (is_callable(_rule[$ "check"])) _rule.check(_value, _label);
}


// [4] EXAMPLE FUNCTION AND ITS SCHEMA //

// Schema registration [4.1]
// One schema per function: an array of rules, one rule per argument, matched by position.
// In real use, register each schema at the top level of the script that owns the function.

schema_register("example",
[
    // Scalar rules

    { type: "string", minlen: 1, maxlen: 1 },
    { type: "real", int: true, min: 0, max: 9 },
    { type: "bool" },

    // Whitelist and asset rules
    // allow_none lets -1 and noone through as "no asset".

    { type: "whitelist", allowed: [0, 90, "auto", true] },
    { type: "asset", kind: "object", allow_none: true },

    // Array rule
    // Each slot has its own type and bounds.

    { type: "array", minlen: 1, maxlen: 4, positions:
    [
        { type: "real", int: true, min: 0, max: 10 },
        { type: "string", minlen: 1, maxlen: 5 },
        { type: "bool" }
    ]},

    // Struct rule
    // Each field has its own type and bounds. d is optional (nullable), and
    // strict rejects any field that is not listed, so a typo like "dd" fails.

    { type: "struct", strict: true, fields:
    {
        a: { type: "real", min: 0, max: 100 },
        b: { type: "string", minlen: 1, maxlen: 20 },
        c: { type: "bool" },
        d: { type: "real", nullable: true }
    }},

    // ds_list rule
    // Each entry has its own type and bounds.

    { type: "ds_list", minlen: 1, maxlen: 3, positions:
    [
        { type: "real", min: 0, max: 10 },
        { type: "string", minlen: 1, maxlen: 5 },
        { type: "string", minlen: 1, maxlen: 5 }
    ]},

    // ds_map rule
    // Each key has its own type and bounds.

    { type: "ds_map", minlen: 1, maxlen: 10, fields:
    {
        key: { type: "real", min: 0, max: 100 }
    }},

    // Colour rule

    { type: "colour" },

    // Optional real with an exclusive bound: undefined, or greater than 0.

    { type: "real", nullable: true, min_exclusive: 0 },

    // Custom rule
    // The callback throws if the value is not acceptable.

    { type: "custom", check: function(_value, _label)
    {
        if (!is_string(_value) || string_char_at(_value, 1) != "x") throw $"{_label}: must be a string starting with x";
    }},

    // Tilemap rule
    // Rows of columns, indexed [row][column]. Optional (nullable). Each cell is a
    // struct with exactly these fields; strict rejects any others.

    { type: "array", nullable: true, minlen: 1, items:
        { type: "array", minlen: 1, items:
            { type: "struct", strict: true,

                fields:
                {
                    // Sprite asset
                    sprite: { type: "asset", kind: "sprite" },

                    // Image index: whole number. The upper bound depends on the
                    // sprite, so it is checked in the check callback below.
                    index: { type: "real", int: true, min: 0 },

                    // Rotation in degrees: one of four values
                    angle: { type: "whitelist", allowed: [0, 90, 180, 270] },

                    // Alpha: whole number from 0 to 99
                    alpha: { type: "real", int: true, min: 0, max: 99 }
                },

                // index must be a valid image of this tile's own sprite.
                // Runs after the fields have passed, so sprite is a real sprite.
                check: function(_tile, _label)
                {
                    var _images = sprite_get_number(_tile.sprite);

                    if (_tile.index >= _images) throw $"{_label}.index: {_tile.index} is outside the sprite's {_images} images";
                }
            }
        }
    }
],

// After hook: cross-argument check, runs once every rule above has passed.
// Here arg 1 is used as an index into the list in arg 7.

function(_args, _name)
{
    if (_args[1] >= ds_list_size(_args[7])) throw $"{_name}: arg 1 ({_args[1]}) is outside the list in arg 7 (size {ds_list_size(_args[7])})";
});

// Example function [4.2]
// Shows the intended pattern: validate the arguments first, then run the body.

function example(_letter, _number, _bool, _whitelist, _asset, _array, _struct, _list, _map, _colour, _optional, _custom, _tilemap)
{
    validate("example", [_letter, _number, _bool, _whitelist, _asset, _array, _struct, _list, _map, _colour, _optional, _custom, _tilemap]);
}


// [5] TEST CODE //

// validate_test [5.1]

/// @function validate_test()
/// @description Builds a valid set of arguments and calls example(), which should pass. Call manually (e.g. from a test object's Create event). Requires obj_unit_test and spr_unit_test to exist. Cleans up its ds structures afterwards.

function validate_test()
{
    // Array [5.1a]

    var _test_array = [1, "1", true];

    // Struct [5.1b]
    // d is omitted on purpose: it is nullable, so the struct still passes.
    // Add a field such as "dd : 1" to see the strict failure.

    var _test_struct =
    {
        a : 1,
        b : "1",
        c : true
    };

    // ds_list [5.1c]

    var _test_list = ds_list_create();
    ds_list_add(_test_list, 1);
    ds_list_add(_test_list, "1");
    ds_list_add(_test_list, "true");

    // ds_map [5.1d]

    var _test_map = ds_map_create();
    ds_map_add(_test_map, "key", 0);   // Remove this line to see the empty-map failure.

    // Tilemap [5.1e]
    // A 2 x 2 grid of the same tile. Things to try: index 99 (fails, the sprite
    // has fewer images), angle 45 (not allowed), alpha 100 (above max), alpha
    // 50.5 (not a whole number), or an extra field (rejected by strict).

    var _tile = { sprite: spr_unit_test, index: 0, angle: 90, alpha: 50 };
    var _test_tilemap = [[_tile, _tile], [_tile, _tile]];

    // Call the example function [5.1f]
    // The finally block guarantees cleanup even if validation throws.
    // Things to try: pass noone for the asset (allowed), 0 for the optional
    // real (fails, must be above 0), or 5 for arg 1 (fails the after hook,
    // the list only has 3 entries).

    try
    {
        example("A", 0, true, 90, obj_unit_test, _test_array, _test_struct, _test_list, _test_map, c_lime, undefined, "x1", _test_tilemap);
        show_debug_message("validate_test: passed");
    }
    finally
    {
        // Cleanup [5.1g]

        ds_list_destroy(_test_list);
        ds_map_destroy(_test_map);
    }
}
