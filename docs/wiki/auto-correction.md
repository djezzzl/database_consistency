The tool has an auto-correction option supported. You can run it with the following command:

```bash
$ bundle exec database_consistency -f
```

Offenses that cannot be fixed automatically are listed as skipped, with the reason when there is one.

## Uniqueness validations with conditions

A uniqueness validation with `conditions` needs a partial unique index (`where:`), not a full one, which would reject rows the validation allows. Autofix generates it from the conditions, which it renders to SQL once, when it generates the migration.

The fix is skipped, with a reason, when the database does not support partial indexes (MySQL) or when the conditions are more than a plain `where` on the model's own table (such as `order`, joins, subqueries, casts, function calls, session values such as `CURRENT_TIMESTAMP` or `SESSION_USER`, comments, date or time literals such as a `1.day.ago` cutoff, or literals with backslash or dollar quoting).

The migration asks you to double-check the conditions unless they map directly onto the index: a single `=` or `IS NULL` comparison of one of the model's own columns with a value, as written with a one-key hash such as `where(deleted_at: nil)` or `where(active: true)`. SQL strings, lists (`IN`), ranges, `where.not`, `or` and several clauses get the note, since a value computed when the conditions run (such as a `Current` attribute) would be frozen in the index.

## Scoping auto-correction to specific checkers

Pair `--autofix` with `--only-checkers=LIST` to restrict auto-correction to a comma-separated list of checker class names. Offenses from every other checker are left untouched.

```bash
# Fix only ColumnPresenceChecker offenses:
$ bundle exec database_consistency --autofix --only-checkers=ColumnPresenceChecker

# Fix ColumnPresenceChecker and NullConstraintChecker offenses:
$ bundle exec database_consistency -f --only-checkers=ColumnPresenceChecker,NullConstraintChecker
```

Names must match the checker class name exactly (e.g. `ColumnPresenceChecker`, not `column_presence_checker`). Unknown names are rejected before any checks run, with a non-zero exit code and a list of the valid names. `--only-checkers` is not accepted together with `--generate-todo`.

`--only-checkers` also works without `--autofix`, in which case it limits the audit itself (see [Limiting the audit to specific checkers](#limiting-the-audit-to-specific-checkers)).

## Limiting the audit to specific checkers

Without `--autofix`, `--only-checkers=LIST` runs only the listed checkers; the other checkers are not run at all. A `Limited audit` notice is printed before the audit results, because a clean result then covers only the listed checkers. With `--format=json` the notice goes to stderr and the JSON document gets a `coverage` entry (`{"only_checkers": [...]}`) instead. The exit status is unchanged: non-zero if a selected checker reports an offense or a check raises an error. Without the option every enabled checker runs.

```bash
$ bundle exec database_consistency --only-checkers=ColumnPresenceChecker,NullConstraintChecker
```

## Multiple databases

Each migration is written for the database that owns the table it changes. On Rails 6.0+, it goes to the first `migrations_paths` entry of that database in `config/database.yml` (as `rails generate migration --database` does), and its version follows the migrations already there. The directory is created when missing. Databases without `migrations_paths` use the application's migrations path (`db/migrate` by default). Replicas and databases with `database_tasks: false` are skipped with a message, because Rails does not migrate them.

Older Rails versions don't support per-database migrations paths, so all migrations go to the application's migrations path.
