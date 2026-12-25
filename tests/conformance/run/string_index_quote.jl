# `StringIndexError` escapes the characters it offers as `escape_string` does: `"` is escaped (#1581).
"é\""[2]
