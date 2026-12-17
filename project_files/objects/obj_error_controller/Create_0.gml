// =============================================================================
// ERROR CONTROLLER OVERVIEW
// =============================================================================
// Index here...
// =============================================================================

exception_unhandled_handler(function(_ex)
{
    show_debug_message("ERROR: " + _ex.message);
	
    show_debug_message("--- Stack trace ---");

    for (var i = 0; i < array_length(_ex.stacktrace); i++)
    {
        show_debug_message(string(i) + ": " + _ex.stacktrace[i]);
    }

	//sentry_send_error(_ex);
    return 0;
});

// ---------- SCHEMAS ----------

global.schemas = {};

global.schemas[$ "example"] =
[
    { type: "string", minlen: 1, maxlen: 1 },
    { type: "real", int: true, min: 0, max: 9 },
    { type: "bool" },
    { type: "whitelist", allowed: [0, 90, "auto", true] },
    { type: "asset", kind: "object" },

    { type: "array", minlen: 1, maxlen: 3, positions: [
        { type: "real" },
        { type: "string" },
        { type: "bool" }
    ]},

    { type: "struct", fields: {
        a: { type: "real" },
        b: { type: "string" },
        c: { type: "bool" }
    }},

    { type: "ds_list", minlen: 1, maxlen: 3, positions: [
        { type: "real" },
        { type: "string" },
        { type: "string" }
    ]},

    { type: "ds_map", minlen: 1, maxlen: 10, fields: {
        key: { type: "real" }
    }}
];

// ---------- TEST CODE (Create event) ----------

array[0] = 1;
array[1] = "1";
array[2] = true;
array[3] = true;

struct =
{
    a : 1,
    b : "1",
	c : true
};

list = ds_list_create();
ds_list_add(list, 1);
ds_list_add(list, "1");
ds_list_add(list, "true");

map = ds_map_create();
ds_map_add(map, "key", 0);   // uncomment to make the map non-empty and pass

example("A", 0, true, 90, obj_unit_test, array, struct, list, map);

// ---------- EXAMPLE FUNCTION ----------

function example(_letter, _number, _bool, _whitelist, _asset, _array, _struct, _list, _map)
{
    validate("example", [_letter, _number, _bool, _whitelist, _asset, _array, _struct, _list, _map]);
}


// ---------- VALIDATOR ----------

/// @function validate(_rules, _args, _fname)
/// @description Checks each argument against its rule. Throws an error on the first failure. Never alters values.
/// @param {Array}  _rules  One rule per argument, matched by position.
/// @param {Array}  _args   The values to check, in the same order as the rules.
/// @param {String} _fname  Name of the calling function, used in error messages.

/// @function validate(_fname, _args)
/// @description Looks up the schema registered under _fname and checks each argument against it. Throws on the first failure. Never alters values.
/// @param {String} _fname  Name the schema is registered under. Also used in error messages.
/// @param {Array}  _args   The values to check, in the same order as the schema's rules.

function validate(_fname, _args)
{
    if (!variable_struct_exists(global.schemas, _fname))
    {
        throw $"{_fname}: no schema registered under this name";
    }

    var _rules = global.schemas[$ _fname];

    if (array_length(_args) > array_length(_rules))
    {
        throw $"{_fname}: got {array_length(_args)} arguments but only {array_length(_rules)} rules";
    }

    for (var i = 0; i < array_length(_rules); i++)
    {
        var _value = (i < array_length(_args)) ? _args[i] : undefined;
        validate_value(_value, _rules[i], $"{_fname} arg {i}");
    }
}

/// @function validate_value(_value, _rule, _label)
/// @description Checks one value against one rule. Throws on failure.

function validate_value(_value, _rule, _label)
{
    switch (_rule.type)
    {
        case "string":

            if (!is_string(_value)) throw $"{_label}: expected a string, got {typeof(_value)}";

            if (variable_struct_exists(_rule, "minlen") && string_length(_value) < _rule.minlen) throw $"{_label}: string shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && string_length(_value) > _rule.maxlen) throw $"{_label}: string longer than {_rule.maxlen}";

        break;

        case "real":

            if (!is_real(_value) || is_nan(_value)) throw $"{_label}: expected a real number, got {typeof(_value)}";
            if (_rule[$ "int"] == true && _value != floor(_value)) throw $"{_label}: expected an integer, got {_value}";

            if (variable_struct_exists(_rule, "min") && _value < _rule.min) throw $"{_label}: {_value} is below min {_rule.min}";
            if (variable_struct_exists(_rule, "max") && _value > _rule.max) throw $"{_label}: {_value} is above max {_rule.max}";

        break;

        case "bool":

            if (!is_bool(_value)) throw $"{_label}: expected a bool, got {typeof(_value)}";

        break;

        case "whitelist":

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

            if (!_found) throw $"{_label}: '{_value}' is not an allowed value";

        break;

        case "asset":

            if (typeof(_value) != "ref") throw $"{_label}: expected an asset reference, got {typeof(_value)}";

            if (variable_struct_exists(_rule, "kind"))
            {
                var _ok = false;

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

                if (!_ok) throw $"{_label}: not a valid {_rule.kind}";
            }

        break;

        case "array":

            if (!is_array(_value)) throw $"{_label}: expected an array, got {typeof(_value)}";

            if (variable_struct_exists(_rule, "minlen") && array_length(_value) < _rule.minlen) throw $"{_label}: array shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && array_length(_value) > _rule.maxlen) throw $"{_label}: array longer than {_rule.maxlen}";

            // items: one rule applied to every element
            if (variable_struct_exists(_rule, "items"))
            {
                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.items, $"{_label}[{i}]");
                }
            }

            // positions: one rule per index
            if (variable_struct_exists(_rule, "positions"))
            {
                if (array_length(_value) != array_length(_rule.positions)) throw $"{_label}: expected {array_length(_rule.positions)} elements, got {array_length(_value)}";

                for (var i = 0; i < array_length(_value); i++)
                {
                    validate_value(_value[i], _rule.positions[i], $"{_label}[{i}]");
                }
            }

        break;

        case "struct":

            if (!is_struct(_value)) throw $"{_label}: expected a struct, got {typeof(_value)}";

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

        case "ds_list":

            if (typeof(_value) != "ref" || !ds_exists(_value, ds_type_list)) throw $"{_label}: not a valid ds_list";

            if (variable_struct_exists(_rule, "minlen") && ds_list_size(_value) < _rule.minlen) throw $"{_label}: list shorter than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && ds_list_size(_value) > _rule.maxlen) throw $"{_label}: list longer than {_rule.maxlen}";

            // positions: one rule per index
            if (variable_struct_exists(_rule, "positions"))
            {
                if (ds_list_size(_value) != array_length(_rule.positions)) throw $"{_label}: expected {array_length(_rule.positions)} entries, got {ds_list_size(_value)}";

                for (var i = 0; i < ds_list_size(_value); i++)
                {
                    validate_value(ds_list_find_value(_value, i), _rule.positions[i], $"{_label}[{i}]");
                }
            }

        break;

        case "ds_map":

            if (typeof(_value) != "ref" || !ds_exists(_value, ds_type_map)) throw $"{_label}: not a valid ds_map";

            if (variable_struct_exists(_rule, "minlen") && ds_map_size(_value) < _rule.minlen) throw $"{_label}: map smaller than {_rule.minlen}";
            if (variable_struct_exists(_rule, "maxlen") && ds_map_size(_value) > _rule.maxlen) throw $"{_label}: map larger than {_rule.maxlen}";

            // fields: one rule per key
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

        default:

            throw $"{_label}: unknown rule type '{_rule.type}'";
    }
}