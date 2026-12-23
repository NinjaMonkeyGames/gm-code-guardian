// =============================================================================
// INPUT VALIDATION OVERVIEW
// =============================================================================
//
// Schema-based argument validation for functions. Top-level code in this
// script runs once at game start, before the first room. Functions declared
// here are global and callable from any object or script.
//
// 0   Initialisation
//     0.1 Schema storage
// 1   Validation
//     1.1 schema_register
//         1.1a Schema check
//     1.2 validate
//         1.2a Schema lookup   1.2b Argument count check
//         1.2c Rule loop
//     1.3 validate_value
//         1.3a nullable        1.3b string      1.3c real
//         1.3d int32 / int64   1.3e bool        1.3f colour
//         1.3g asset           1.3h whitelist   1.3i array
//         1.3j struct          1.3k ds_list     1.3l ds_map
//         1.3m default (unknown rule type)
//         1.3n check callback (runs after the built-in checks)
//     1.4 validate_is_ds
//     1.5 validate_fail
// 2   Schema checking
//     2.1 schema_check
//     2.2 schema_check_rule
//         2.2a Rule shape      2.2b Type        2.2c Options
//         2.2d Required        2.2e Limits      2.2f Bit-width limits
//         2.2g sprite_index fields
//     2.3 schema_check_kind
//     2.4 schema_check_table
//     2.5 schema_fail
// 3   Schemas
//     3.1 example function
//         3.1a string   3.1b real    3.1c bool    3.1d whitelist
//         3.1e array    3.1f struct  3.1g ds_list 3.1h ds_map
//
// CALL STYLE
//   validate("function_name", _arg0, _arg1, _arg2, ...);
//   Arguments are passed in the same order as the schema's rules, spread out
//   (not wrapped in an array).
//
// RULE REFERENCE
//   string          minlen, maxlen      characters
//   real            number, min, max    number: "whole", "decimal" or "either" (default)
//                                       min and max are inclusive
//   int32           min, max            whole number inside a signed 32-bit integer
//   int64           min, max            whole number inside a signed 64-bit integer
//   bool            (no options)
//   colour          (whole number 0 to 16777215)
//   asset           kind                optional: "sprite", "sound", "object", "room",
//                                       "font", "path", "script", "timeline",
//                                       "sequence", "animcurve"
//   whitelist       allowed: [...]      any datatype, strict match on type and value
//   array           minlen, maxlen, items, positions
//   struct          fields, sprite_index
//                   (sprite_index: { sprite: "field", index: "field" } = that index must exist in that sprite)
//   ds_list         minlen, maxlen, positions
//   ds_map          minlen, maxlen, fields
//
// OPTIONS ON ANY RULE
//   nullable: true                    undefined is accepted, all other checks skipped
//   check: function(_value, _label)   extra check that runs after the built-in checks
//                                     pass. Use validate_fail() to report a failure.
//
// Every limit is optional. Leave it out and that limit is not checked.
// Containers nest to any depth: a rule inside items, positions or fields can
// itself be an array, struct, ds_list or ds_map rule.
//
// NUMBER TYPES
//   real    any number, whole or fractional (a 64-bit double).
//   int32   whole number from -2147483648 to 2147483647. Accepts a plain real
//           or a value typed int32.
//   int64   whole number from -2^63 to 2^63 - 1. Accepts a plain real, int32 or
//           int64 value. A plain real is only exact up to 2^53 (9007199254740992),
//           so pass very large values as int64 values, not reals.
//   Unsigned types are not supported: GameMaker has no unsigned integer type,
//   and a real cannot hold 2^64 - 1 exactly.
//
// EXTRA DATA
//   Where a rule lists what it expects (struct fields, ds_map fields, array or
//   ds_list positions), anything beyond that list fails: unexpected struct
//   fields, unexpected ds_map keys, and extra array or ds_list elements.
//   Rules with no such list (for example items only) accept any content.
//
// ERRORS
//   Every data failure is thrown by validate_fail [1.5]. The fixed wording of
//   each message is written in UPPERCASE in the source, and validate_fail also
//   converts the whole message (including the values in it) to UPPERCASE, so
//   validation errors stand out from other errors.
//
// SCHEMA ERRORS
//   schema_register runs schema_check [2.1] on every schema as it registers, at
//   game start. A mistake in a schema (unknown option, wrong kind of value,
//   missing type, min above max) throws via schema_fail [2.5] with the prefix
//   SCHEMA ERROR, so it is easy to tell apart from a data error.
//
// TAG KEY
//   [n]      Stage            [n.n]    Section
//   [n.na]   Sub-section      [n.na.n] Step inside a sub-section
//   A step that is a single line is commented inline at the end of that line.
//   In the schemas stage, a section is a main function (such as the example function)
//   or the group of helper functions that belong to it. Each argument group is a sub-section.
//   Stage numbers start at 0. A comment that describes code is followed by a blank line.
// =============================================================================


// [0] INITIALISATION //

// Schema storage [0.1]
// Registered validation schemas, keyed by function name. Created here, and
// again by schema_register [1.1] if needed, so registering works no matter
// which script runs first.

if (!variable_global_exists("schemas")) global.schemas = {};


// [1] VALIDATION //

// schema_register [1.1]

/// @function                               schema_register(_function_name, _rules)
/// @description                            Checks the schema is well formed, then registers it: an array of rules, one rule per argument, matched by position.
/// @param        {String}  _function_name  Name the schema is registered under.
/// @param        {Array}   _rules          One rule struct per argument.

function schema_register(_function_name, _rules)
{
    if (!variable_global_exists("schemas")) global.schemas = {};   // Make sure the store exists

    // Schema check [1.1a]
    // Throws a SCHEMA ERROR if the schema is malformed, so a bad schema fails at game start.

    schema_check(_function_name, _rules);

    global.schemas[$ _function_name] = _rules;
}

// validate [1.2]

/// @function                               validate(_function_name, ...)
/// @description                            Checks every argument after the name against the schema registered under that name. Throws on the first failure.
/// @param        {String}  _function_name  Name the schema is registered under. Also used in error messages.
/// @param        {Any}     ...             The values to check, in the same order as the schema's rules.

function validate(_function_name)
{
    // Schema lookup [1.2a]

    var _rules = variable_global_exists("schemas") ? global.schemas[$ _function_name] : undefined;

    if (is_undefined(_rules)) validate_fail($"{_function_name}: NO SCHEMA REGISTERED UNDER THIS NAME");

    // Argument count check [1.2b]
    // Fewer arguments than rules is allowed (missing ones are checked as undefined).

    var _supplied = argument_count - 1;

    if (_supplied > array_length(_rules)) validate_fail($"{_function_name}: GOT {_supplied} ARGUMENTS BUT ONLY {array_length(_rules)} RULES");

    // Rule loop [1.2c]
    // Argument i is argument[i + 1], because argument[0] is the function name.

    for (var i = 0; i < array_length(_rules); i++)
    {
        var _value = (i < _supplied) ? argument[i + 1] : undefined;

        validate_value(_value, _rules[i], $"{_function_name} arg {i}");
    }
}

// validate_value [1.3]

/// @function                       validate_value(_value, _rule, _label)
/// @description                    Checks one value against one rule. Throws on failure.
/// @param        {Any}     _value  The value to check.
/// @param        {Struct}  _rule   The rule to check it against.
/// @param        {String}  _label  Path to the value, used in error messages.

function validate_value(_value, _rule, _label)
{
    // nullable [1.3a]
    // A nullable rule accepts undefined and skips every other check.

    if (_rule[$ "nullable"] == true && is_undefined(_value)) return;

    switch (_rule.type)
    {
        // string [1.3b]

        case "string":

            if (!is_string(_value)) validate_fail($"{_label}: EXPECTED A STRING, GOT {typeof(_value)}");   // Type check [1.3b.1]

            // Length limits [1.3b.2]

            if (variable_struct_exists(_rule, "minlen") && string_length(_value) < _rule.minlen) validate_fail($"{_label}: STRING LENGTH {string_length(_value)} IS BELOW MINLEN {_rule.minlen}");
            if (variable_struct_exists(_rule, "maxlen") && string_length(_value) > _rule.maxlen) validate_fail($"{_label}: STRING LENGTH {string_length(_value)} IS ABOVE MAXLEN {_rule.maxlen}");

        break;

        // real [1.3c]

        case "real":

            if (!is_real(_value) || is_nan(_value)) validate_fail($"{_label}: EXPECTED A REAL NUMBER, GOT {typeof(_value)}");   // Type check, NaN rejected [1.3c.1]

            // Number kind [1.3c.2]
            // number: "whole" (no fraction), "decimal" (has a fraction) or "either" (default).

            var _number = variable_struct_exists(_rule, "number") ? _rule.number : "either";

            if (_number != "whole" && _number != "decimal" && _number != "either") validate_fail($"{_label}: UNKNOWN NUMBER KIND '{_number}'");
            if (_number == "whole" && _value != floor(_value)) validate_fail($"{_label}: EXPECTED A WHOLE NUMBER, GOT {_value}");
            if (_number == "decimal" && _value == floor(_value)) validate_fail($"{_label}: EXPECTED A DECIMAL NUMBER, GOT {_value}");

            // Range limits, inclusive [1.3c.3]

            if (variable_struct_exists(_rule, "min") && _value < _rule.min) validate_fail($"{_label}: {_value} IS BELOW MIN {_rule.min}");
            if (variable_struct_exists(_rule, "max") && _value > _rule.max) validate_fail($"{_label}: {_value} IS ABOVE MAX {_rule.max}");

        break;

        // int32 / int64 [1.3d]

        case "int32":
        case "int64":

            // Type check: a number, not a bool and not NaN [1.3d.1]

            if (is_bool(_value) || (!is_real(_value) && !is_int32(_value) && !is_int64(_value)) || (is_real(_value) && is_nan(_value))) validate_fail($"{_label}: EXPECTED AN {_rule.type}, GOT {typeof(_value)}");

            // Whole number that fits the bit width [1.3d.2]
            // A value already typed int32 (or int64, for an int64 rule) always fits.
            // Anything else must be whole and inside the signed range.

            if (!(is_int32(_value) || (_rule.type == "int64" && is_int64(_value))))
            {
                var _limit = (_rule.type == "int32") ? power(2, 31) : power(2, 63);

                if (_value != floor(_value)) validate_fail($"{_label}: EXPECTED A WHOLE NUMBER, GOT {_value}");
                if (_value < -_limit || _value >= _limit) validate_fail($"{_label}: {_value} DOES NOT FIT IN A SIGNED {_rule.type}");
            }

            // Range limits, inclusive [1.3d.3]

            if (variable_struct_exists(_rule, "min") && _value < _rule.min) validate_fail($"{_label}: {_value} IS BELOW MIN {_rule.min}");
            if (variable_struct_exists(_rule, "max") && _value > _rule.max) validate_fail($"{_label}: {_value} IS ABOVE MAX {_rule.max}");

        break;

        // bool [1.3e]

        case "bool":

            if (!is_bool(_value)) validate_fail($"{_label}: EXPECTED A BOOL, GOT {typeof(_value)}");   // Type check [1.3e.1]

        break;

        // colour [1.3f]

        case "colour":

            if (!is_real(_value) || is_nan(_value)) validate_fail($"{_label}: EXPECTED A COLOUR, GOT {typeof(_value)}");   // Type check, NaN rejected [1.3f.1]
            if (_value != floor(_value) || _value < 0 || _value > 16777215) validate_fail($"{_label}: {_value} IS NOT A VALID COLOUR");   // Whole number from 0 (c_black) to 16777215 (c_white) [1.3f.2]

        break;

        // asset [1.3g]

        case "asset":

            if (typeof(_value) != "ref") validate_fail($"{_label}: EXPECTED AN ASSET REFERENCE, GOT {typeof(_value)}");   // Type check [1.3g.1]

            // Kind check, only when the rule names a kind [1.3g.2]

            if (variable_struct_exists(_rule, "kind"))
            {
                var _ok = false;

                // Existence check per asset kind [1.3g.3]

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
                        validate_fail($"{_label}: UNKNOWN ASSET KIND '{_rule.kind}'");
                }

                if (!_ok) validate_fail($"{_label}: NOT A VALID {_rule.kind} ASSET");   // Reject if the asset is not of that kind [1.3g.4]
            }

        break;

        // whitelist [1.3h]

        case "whitelist":

            // Search the allowed values [1.3h.1]
            // Strict: type and value must both match, so "90" and 90 are different entries.

            var _found = false;

            for (var i = 0; i < array_length(_rule.allowed); i++)
            {
                if (typeof(_value) == typeof(_rule.allowed[i]) && _value == _rule.allowed[i])
                {
                    _found = true;
                    break;
                }
            }

            if (!_found) validate_fail($"{_label}: '{_value}' IS NOT AN ALLOWED VALUE");   // Reject if not found [1.3h.2]

        break;

        // array [1.3i]

        case "array":

            if (!is_array(_value)) validate_fail($"{_label}: EXPECTED AN ARRAY, GOT {typeof(_value)}");   // Type check [1.3i.1]

            // Size limits [1.3i.2]

            if (variable_struct_exists(_rule, "minlen") && array_length(_value) < _rule.minlen) validate_fail($"{_label}: ARRAY SIZE {array_length(_value)} IS BELOW MINLEN {_rule.minlen}");
            if (variable_struct_exists(_rule, "maxlen") && array_length(_value) > _rule.maxlen) validate_fail($"{_label}: ARRAY SIZE {array_length(_value)} IS ABOVE MAXLEN {_rule.maxlen}");

            // items: one rule applied to every element [1.3i.3]

            if (variable_struct_exists(_rule, "items"))
            {
                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.items, $"{_label}[{i}]");
                }
            }

            // positions: one rule per index [1.3i.4]

            if (variable_struct_exists(_rule, "positions"))
            {
                for (var j = 0; j < array_length(_rule.positions); j++)
                {
                    var _element = (j < array_length(_value)) ? _value[j] : undefined;

                    validate_value(_element, _rule.positions[j], $"{_label}[{j}]");
                }

                if (array_length(_value) > array_length(_rule.positions)) validate_fail($"{_label}: ARRAY HAS {array_length(_value)} ELEMENTS BUT THE RULE ONLY DEFINES {array_length(_rule.positions)}");   // Extra elements beyond the last position [1.3i.5]
            }

        break;

        // struct [1.3j]

        case "struct":

            if (!is_struct(_value)) validate_fail($"{_label}: EXPECTED A STRUCT, GOT {typeof(_value)}");   // Type check [1.3j.1]

            // fields: one rule per field [1.3j.2]
            // A missing field reads as undefined and fails its own check.

            if (variable_struct_exists(_rule, "fields"))
            {
                var _names = struct_get_names(_rule.fields);

                for (var i = 0; i < array_length(_names); i++)
                {
                    validate_value(_value[$ _names[i]], _rule.fields[$ _names[i]], $"{_label}.{_names[i]}");
                }

                // Unexpected fields [1.3j.3]

                var _given = struct_get_names(_value);

                for (var k = 0; k < array_length(_given); k++)
                {
                    if (!variable_struct_exists(_rule.fields, _given[k])) validate_fail($"{_label}.{_given[k]}: UNEXPECTED FIELD");
                }
            }

            // sprite_index: index must exist in the sprite [1.3j.4]
            // Runs after the fields have passed, so the sprite is already known to be valid.

            if (variable_struct_exists(_rule, "sprite_index"))
            {
                var _images    = sprite_get_number(_value[$ _rule.sprite_index.sprite]);
                var _image_idx = _value[$ _rule.sprite_index.index];

                if (_image_idx >= _images) validate_fail($"{_label}.{_rule.sprite_index.index}: {_image_idx} IS ABOVE MAX {_images - 1} FOR THIS SPRITE");
            }

        break;

        // ds_list [1.3k]

        case "ds_list":

            if (!validate_is_ds(_value, ds_type_list)) validate_fail($"{_label}: EXPECTED A VALID DS_LIST, GOT {typeof(_value)}");   // Existence check [1.3k.1]

            // Size limits [1.3k.2]

            if (variable_struct_exists(_rule, "minlen") && ds_list_size(_value) < _rule.minlen) validate_fail($"{_label}: LIST SIZE {ds_list_size(_value)} IS BELOW MINLEN {_rule.minlen}");
            if (variable_struct_exists(_rule, "maxlen") && ds_list_size(_value) > _rule.maxlen) validate_fail($"{_label}: LIST SIZE {ds_list_size(_value)} IS ABOVE MAXLEN {_rule.maxlen}");

            // positions: one rule per index [1.3k.3]

            if (variable_struct_exists(_rule, "positions"))
            {
                for (var j = 0; j < array_length(_rule.positions); j++)
                {
                    var _entry = (j < ds_list_size(_value)) ? ds_list_find_value(_value, j) : undefined;

                    validate_value(_entry, _rule.positions[j], $"{_label}[{j}]");
                }

                if (ds_list_size(_value) > array_length(_rule.positions)) validate_fail($"{_label}: LIST HAS {ds_list_size(_value)} ENTRIES BUT THE RULE ONLY DEFINES {array_length(_rule.positions)}");   // Extra entries beyond the last position [1.3k.4]
            }

        break;

        // ds_map [1.3l]

        case "ds_map":

            if (!validate_is_ds(_value, ds_type_map)) validate_fail($"{_label}: EXPECTED A VALID DS_MAP, GOT {typeof(_value)}");   // Existence check [1.3l.1]

            // Size limits [1.3l.2]

            if (variable_struct_exists(_rule, "minlen") && ds_map_size(_value) < _rule.minlen) validate_fail($"{_label}: MAP SIZE {ds_map_size(_value)} IS BELOW MINLEN {_rule.minlen}");
            if (variable_struct_exists(_rule, "maxlen") && ds_map_size(_value) > _rule.maxlen) validate_fail($"{_label}: MAP SIZE {ds_map_size(_value)} IS ABOVE MAXLEN {_rule.maxlen}");

            // fields: one rule per key [1.3l.3]
            // A missing key reads as undefined and fails its own check.

            if (variable_struct_exists(_rule, "fields"))
            {
                var _keys = struct_get_names(_rule.fields);

                for (var i = 0; i < array_length(_keys); i++)
                {
                    validate_value(ds_map_find_value(_value, _keys[i]), _rule.fields[$ _keys[i]], $"{_label}.{_keys[i]}");
                }

                // Unexpected keys [1.3l.4]

                var _extra_key = ds_map_find_first(_value);

                while (!is_undefined(_extra_key))
                {
                    if (!variable_struct_exists(_rule.fields, string(_extra_key))) validate_fail($"{_label}.{_extra_key}: UNEXPECTED KEY");

                    _extra_key = ds_map_find_next(_value, _extra_key);
                }
            }

        break;

        // default: unknown rule type [1.3m]

        default:

            validate_fail($"{_label}: UNKNOWN RULE TYPE '{_rule.type}'");
    }

    // check callback [1.3n]
    // Any rule may carry a check(_value, _label) callback. It runs after the
    // built-in checks have passed, so the value already has the right type.
    // Use it when a limit depends on another value.

    if (is_callable(_rule[$ "check"])) _rule.check(_value, _label);
}

// validate_is_ds [1.4]

/// @function                       validate_is_ds(_value, _ds_type)
/// @description                    True if _value is the id of an existing ds structure of that type. Accepts a plain number id or a ref id.
/// @param        {Any}   _value    The value to check.
/// @param        {Real}  _ds_type  ds_type_list, ds_type_map, etc.
/// @returns      {Bool}

function validate_is_ds(_value, _ds_type)
{
    if (!is_real(_value) && !is_int32(_value) && !is_int64(_value) && typeof(_value) != "ref") return false;

    return ds_exists(_value, _ds_type);
}

// validate_fail [1.5]

/// @function                         validate_fail(_message)
/// @description                      Throws _message converted to UPPERCASE, so validation errors stand out from other errors. Every data failure in this script goes through here.
/// @param        {String}  _message  The error message.

function validate_fail(_message)
{
    throw string_upper(_message);
}


// [2] SCHEMA CHECKING //

/**
 * @description Checks that a schema is well formed when it is registered, so a
 * mistake in a schema fails loudly at game start instead of silently switching
 * off a check. Checks the shape of the schema only, never the data.
 */

// schema_check [2.1]

/// @function                               schema_check(_function_name, _rules)
/// @description                            Checks a whole schema: the name, the rule array, and every rule in it. Throws a SCHEMA ERROR on the first problem.
/// @param        {String}  _function_name  Name the schema is registered under.
/// @param        {Array}   _rules          One rule struct per argument.

function schema_check(_function_name, _rules)
{
    if (!is_string(_function_name)) schema_fail("FUNCTION NAME MUST BE A STRING, GOT " + typeof(_function_name));
    if (!is_array(_rules)) schema_fail($"{_function_name}: RULES MUST BE AN ARRAY, GOT {typeof(_rules)}");

    for (var i = 0; i < array_length(_rules); i++)
    {
        schema_check_rule(_rules[i], $"{_function_name} RULE {i}");
    }
}

// schema_check_rule [2.2]

/// @function                      schema_check_rule(_rule, _path)
/// @description                   Checks one rule, and every rule nested inside it through items, positions and fields. Throws a SCHEMA ERROR on the first problem.
/// @param        {Struct}  _rule  The rule to check.
/// @param        {String}  _path  Path to the rule, used in error messages.

function schema_check_rule(_rule, _path)
{
    if (!is_struct(_rule)) schema_fail($"{_path}: RULE MUST BE A STRUCT, GOT {typeof(_rule)}");   // Rule shape [2.2a]

    // Type [2.2b]
    // Must be present, must be a string, and must be a known rule type.

    if (!variable_struct_exists(_rule, "type")) schema_fail($"{_path}: RULE HAS NO TYPE");
    if (!is_string(_rule.type)) schema_fail($"{_path}: TYPE MUST BE A STRING, GOT {typeof(_rule.type)}");

    var _table = schema_check_table();

    if (!variable_struct_exists(_table.options, _rule.type)) schema_fail($"{_path}: UNKNOWN RULE TYPE '{_rule.type}'");

    var _allowed = _table.options[$ _rule.type];

    // Options [2.2c]
    // Every option on the rule must be known for this type, and be the right kind of value.

    var _names = struct_get_names(_rule);

    for (var i = 0; i < array_length(_names); i++)
    {
        var _name  = _names[i];
        var _value = _rule[$ _name];

        if (_name == "type") continue;

        // Options every rule accepts

        if (_name == "nullable") { schema_check_kind(_value, "bool", $"{_path}.{_name}");     continue; }
        if (_name == "check")    { schema_check_kind(_value, "callable", $"{_path}.{_name}"); continue; }

        // Options for this type only

        if (!variable_struct_exists(_allowed, _name)) schema_fail($"{_path}: UNKNOWN OPTION '{_name}' FOR TYPE '{_rule.type}'");

        schema_check_kind(_value, _allowed[$ _name], $"{_path}.{_name}");
    }

    // Required options [2.2d]

    var _required = _table.required[$ _rule.type];

    if (!is_undefined(_required))
    {
        for (var j = 0; j < array_length(_required); j++)
        {
            if (!variable_struct_exists(_rule, _required[j])) schema_fail($"{_path}: TYPE '{_rule.type}' NEEDS THE OPTION '{_required[j]}'");
        }
    }

    // Limits [2.2e]
    // A lower limit above its upper limit can never be satisfied.

    if (variable_struct_exists(_rule, "min") && variable_struct_exists(_rule, "max") && _rule.min > _rule.max) schema_fail($"{_path}: MIN {_rule.min} IS ABOVE MAX {_rule.max}");
    if (variable_struct_exists(_rule, "minlen") && variable_struct_exists(_rule, "maxlen") && _rule.minlen > _rule.maxlen) schema_fail($"{_path}: MINLEN {_rule.minlen} IS ABOVE MAXLEN {_rule.maxlen}");

    // Bit-width limits [2.2f]
    // For int32 and int64, min and max must themselves fit the bit width. For
    // int64 the top limit is 2^63 - 1, which a real can only hold as 2^63.

    if (_rule.type == "int32" || _rule.type == "int64")
    {
        var _bit_limit = (_rule.type == "int32") ? power(2, 31) : power(2, 63);
        var _bounds    = ["min", "max"];

        for (var m = 0; m < array_length(_bounds); m++)
        {
            if (!variable_struct_exists(_rule, _bounds[m])) continue;

            var _bound = _rule[$ _bounds[m]];

            if (_bound < -_bit_limit || _bound > _bit_limit - 1) schema_fail($"{_path}: {_bounds[m]} {_bound} DOES NOT FIT IN A SIGNED {_rule.type}");
        }
    }

    // sprite_index fields [2.2g]
    // Both names must be fields of this struct: the sprite an asset rule of kind sprite, the index a number rule.

    if (variable_struct_exists(_rule, "sprite_index") && variable_struct_exists(_rule, "fields"))
    {
        var _sprite_rule = _rule.fields[$ _rule.sprite_index.sprite];
        var _index_rule  = _rule.fields[$ _rule.sprite_index.index];

        if (!is_struct(_sprite_rule) || _sprite_rule[$ "type"] != "asset" || _sprite_rule[$ "kind"] != "sprite") schema_fail($"{_path}.sprite_index: '{_rule.sprite_index.sprite}' MUST BE A FIELD WITH AN ASSET RULE OF KIND SPRITE");
        if (!is_struct(_index_rule) || (_index_rule[$ "type"] != "real" && _index_rule[$ "type"] != "int32" && _index_rule[$ "type"] != "int64")) schema_fail($"{_path}.sprite_index: '{_rule.sprite_index.index}' MUST BE A FIELD WITH A NUMBER RULE");
    }
    else if (variable_struct_exists(_rule, "sprite_index")) schema_fail($"{_path}.sprite_index: NEEDS THE OPTION 'fields'");
}

// schema_check_kind [2.3]

/// @function                       schema_check_kind(_value, _kind, _path)
/// @description                    Checks that an option's value is the kind of value the table says it must be. The kinds "rule", "rules" and "rule_map" recurse into schema_check_rule.
/// @param        {Any}     _value  The option's value.
/// @param        {String}  _kind   The kind it must be (see schema_check_table).
/// @param        {String}  _path   Path to the option, used in error messages.

function schema_check_kind(_value, _kind, _path)
{
    switch (_kind)
    {
        case "real":

            if (!is_real(_value) || is_nan(_value)) schema_fail($"{_path}: MUST BE A REAL NUMBER, GOT {typeof(_value)}");

        break;

        case "bool":

            if (!is_bool(_value)) schema_fail($"{_path}: MUST BE A BOOL, GOT {typeof(_value)}");

        break;

        case "callable":

            if (!is_callable(_value)) schema_fail($"{_path}: MUST BE A FUNCTION, GOT {typeof(_value)}");

        break;

        case "array_nonempty":

            if (!is_array(_value)) schema_fail($"{_path}: MUST BE AN ARRAY, GOT {typeof(_value)}");
            if (array_length(_value) == 0) schema_fail($"{_path}: MUST NOT BE EMPTY");

        break;

        case "number_kind":

            if (!is_string(_value) || (_value != "whole" && _value != "decimal" && _value != "either")) schema_fail($"{_path}: MUST BE \"WHOLE\", \"DECIMAL\" OR \"EITHER\", GOT '{_value}'");

        break;

        case "asset_kind":

            var _kinds = ["sprite", "sound", "object", "room", "font", "path", "script", "timeline", "sequence", "animcurve"];
            var _found = false;

            if (is_string(_value))
            {
                for (var i = 0; i < array_length(_kinds); i++)
                {
                    if (_value == _kinds[i]) { _found = true; break; }
                }
            }

            if (!_found) schema_fail($"{_path}: UNKNOWN ASSET KIND '{_value}'");

        break;

        case "sprite_index":

            if (!is_struct(_value) || !is_string(_value[$ "sprite"]) || !is_string(_value[$ "index"])) schema_fail($"{_path}: MUST BE A STRUCT WITH THE STRING FIELDS SPRITE AND INDEX, NAMING TWO FIELDS OF THE STRUCT");

        break;

        case "rule":

            // One nested rule (items)

            schema_check_rule(_value, _path);

        break;

        case "rules":

            // An array of nested rules (positions)

            if (!is_array(_value)) schema_fail($"{_path}: MUST BE AN ARRAY OF RULES, GOT {typeof(_value)}");

            for (var j = 0; j < array_length(_value); j++)
            {
                schema_check_rule(_value[j], $"{_path}[{j}]");
            }

        break;

        case "rule_map":

            // A struct of nested rules (fields)

            if (!is_struct(_value)) schema_fail($"{_path}: MUST BE A STRUCT OF RULES, GOT {typeof(_value)}");

            var _names = struct_get_names(_value);

            for (var k = 0; k < array_length(_names); k++)
            {
                schema_check_rule(_value[$ _names[k]], $"{_path}.{_names[k]}");
            }

        break;

        default:

            schema_fail($"{_path}: UNKNOWN KIND '{_kind}' IN THE OPTIONS TABLE");
    }
}

// schema_check_table [2.4]

/// @function               schema_check_table()
/// @description            Returns the table of what each rule type accepts. Built on first use, so it does not depend on script load order. Each option maps to the kind of value it must be. To support a new option, add it here and to validate_value [1.3].
/// @returns      {Struct}  { options, required }

function schema_check_table()
{
    if (variable_global_exists("schema_table")) return global.schema_table;

    var _options  = {};
    var _required = {};

    // Options per rule type, each with the kind of value it must be.
    // nullable and check are accepted by every type, so they are not listed.

    _options[$ "string"]    = { minlen: "real", maxlen: "real" };
    _options[$ "real"]      = { number: "number_kind", min: "real", max: "real" };
    _options[$ "int32"]     = { min: "real", max: "real" };
    _options[$ "int64"]     = { min: "real", max: "real" };
    _options[$ "bool"]      = {};
    _options[$ "colour"]    = {};
    _options[$ "asset"]     = { kind: "asset_kind" };
    _options[$ "whitelist"] = { allowed: "array_nonempty" };
    _options[$ "array"]     = { minlen: "real", maxlen: "real", items: "rule", positions: "rules" };
    _options[$ "struct"]    = { fields: "rule_map", sprite_index: "sprite_index" };
    _options[$ "ds_list"]   = { minlen: "real", maxlen: "real", positions: "rules" };
    _options[$ "ds_map"]    = { minlen: "real", maxlen: "real", fields: "rule_map" };

    // Options a type cannot work without.

    _required[$ "whitelist"] = ["allowed"];

    global.schema_table = { options: _options, required: _required };

    return global.schema_table;
}

// schema_fail [2.5]

/// @function                         schema_fail(_message)
/// @description                      Throws _message with the prefix SCHEMA ERROR, converted to UPPERCASE, so a bad schema is easy to tell apart from bad data.
/// @param        {String}  _message  The error message.

function schema_fail(_message)
{
    throw string_upper("SCHEMA ERROR: " + _message);
}


// [3] SCHEMAS //

/**
 * @description One schema per function. Every function in the project that
 * calls validate has its schema here, grouped by the system it belongs to. A
 * schema is an array of rules, one per argument, in argument order.
 */

// example function [3.1]
// One argument of every data type, in the order the example function takes them.
// The same four values (string, real, bool, whitelist) repeat inside each container.

schema_register("example",
[
    // string [3.1a]

    { type: "string", minlen: 1, maxlen: 32 },   // Arg 0: _string

    // real [3.1b]

    { type: "real", number: "whole", min: 0, max: 100 },   // Arg 1: _real

    // bool [3.1c]

    { type: "bool" },   // Arg 2: _bool

    // whitelist [3.1d]
    // Strict match on type and value: "ninety", "90" and 90 are three separate entries.

    { type: "whitelist", allowed: ["ninety", "90", 90] },   // Arg 3: _white_list

    // array [3.1e]
    // Arg 4: _array
    // An array holding one row, and the row holds four values, one rule per position.

    { type: "array", minlen: 1, maxlen: 1, positions:
    [
        { type: "array", positions:
        [
            { type: "string", minlen: 1, maxlen: 32 },
            { type: "real", number: "whole", min: 0, max: 100 },
            { type: "bool" },
            { type: "whitelist", allowed: ["ninety", "90", 90] }
        ]}
    ]},

    // struct [3.1f]
    // Arg 5: _struct
    // Any field not listed here is rejected.

    { type: "struct", fields:
    {
        a : { type: "string", minlen: 1, maxlen: 32 },
        b : { type: "real", number: "whole", min: 0, max: 100 },
        c : { type: "bool" },
        d : { type: "whitelist", allowed: ["ninety", "90", 90] }
    }},

    // ds_list [3.1g]
    // Arg 6: _list
    // One rule per index. Entries beyond the last rule are rejected.

    { type: "ds_list", positions:
    [
        { type: "string", minlen: 1, maxlen: 32 },
        { type: "real", number: "whole", min: 0, max: 100 },
        { type: "bool" },
        { type: "whitelist", allowed: ["ninety", "90", 90] }
    ]},

    // ds_map [3.1h]
    // Arg 7: _map
    // One rule per key. Keys not listed here are rejected.

    { type: "ds_map", fields:
    {
        string     : { type: "string", minlen: 1, maxlen: 32 },
        real       : { type: "real", number: "whole", min: 0, max: 100 },
        bool       : { type: "bool" },
        white_list : { type: "whitelist", allowed: ["ninety", "90", 90] }
    }}
]);
