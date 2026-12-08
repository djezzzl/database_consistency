Use `bundle exec database_consistency --format=json > audit.json` for machine-readable audits.
The default (or `--format=text`) keeps the existing text output. JSON is an audit format, not available with
`--autofix` or `--generate-todo`; installation and help remain text commands.

JSON mode writes one document to stdout and routes configuration, Rails startup, and error diagnostics to stderr.
Exit status remains `0` for an audit without failing checks or execution errors, and `1` for failing checks or
caught execution errors. Unhandled startup/configuration errors also produce an error document and a nonzero exit.
Option-parsing errors also produce an error document when the selected `--format` is `json`, even if an invalid
option appears before it. Format recovery uses the same option parser, including abbreviations and option values;
the last valid format selection wins. Arguments after `--` are positional, not format selections.
Help, version, and completion commands cannot hide an earlier option error during recovery.

The version-1 envelope is:

```json
{"version":1,"findings":[],"errors":[]}
```

`findings` contains every returned report, including successful and warning reports, without text-output grouping.
Each object has exactly the shared report fields: `checker_name`, `table_or_model_name`,
`column_or_attribute_name`, `status`, `error_slug`, and `error_message`.
Names, slugs, statuses, and messages retain their checker-provided values (symbols become JSON strings);
absent values are `null`. Built-in statuses are `ok`, `warning`, and `fail`.
Text is encoded as UTF-8; invalid or unrepresentable bytes are replaced with the Unicode replacement character
so malformed application/exception text cannot invalidate the document.
`error_message` is often `null`: built-in text messages are rendered from `error_slug` and checker-specific
attributes, which are intentionally not part of this schema. Custom reports need only these six readers;
extra custom attributes and `to_h` implementations are not serialized.

`errors` contains actual execution errors as objects with `class` and `message` strings, not audit findings.
If it is nonempty, the audit is incomplete even when `findings` is empty; retained findings may be partial.
A fatal error before reporting yields an empty findings array. An empty error array does not claim that
disabled checks or models were audited. No severity, database identity, source location, or fixability is inferred.
Consumers should check `version` and the process exit status; incompatible schema changes will increment `version`.
