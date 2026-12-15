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

example("A", 0, true, 91);

function example(_letter, _number, _bool, _multi) 
{
    test = validate
	(
        [
            { type: "string", minlen: 1, maxlen: 1 },
            { type: "real", int: true, min: 0, max: 9 },
			{ type: "bool" },
			{ type: "multi", allowed: [0, 90, "auto", true] },
			//{ type: "asset", kind: "sprite" },
			
        ],
        [_letter, _number, _bool, _multi],
        "example"
    );
	
	//show_message(test);
}

/// @function validate(_rules, _args, [_fname])
/// @description										Checks each argument against its rule. Throws an error on the first failure. Never alters values.
/// @param									{Array}		_rules  One rule per argument, matched by position. Each is a struct or a named rule (string).
/// @param									{Array}		_args   The values to check, in the same order as the rules.
/// @param									{String}	[_fname]  Name of the calling function, used in error messages.

function validate(_rules, _args, _fname)
{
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

        case "multi":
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
                    case "sprite":   _ok = sprite_exists(_value);   break;
                    case "sound":    _ok = audio_exists(_value);    break;
                    case "object":   _ok = object_exists(_value);   break;
                    case "room":     _ok = room_exists(_value);     break;
                    case "font":     _ok = font_exists(_value);     break;
                    case "path":     _ok = path_exists(_value);     break;
                    case "script":   _ok = script_exists(_value);   break;
                    case "timeline": _ok = timeline_exists(_value); break;
					case "sequence":   _ok = sequence_exists(_value);   break;
					case "animcurve":  _ok = animcurve_exists(_value);  break;

                    default: throw $"{_label}: unknown asset kind '{_rule.kind}'";
                }
                if (!_ok) throw $"{_label}: not a valid {_rule.kind}";
            }
        break;

        default:
            throw $"{_label}: unknown rule type '{_rule.type}'";
    }
}