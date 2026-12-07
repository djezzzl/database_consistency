The tool has an auto-correction option supported. You can run it with the following command:

```bash
$ bundle exec database_consistency -f
```

Offenses that cannot be fixed automatically are listed as skipped, with the reason when there is one. For example, a uniqueness validation with `conditions` gets a partial unique index (`where:`) built from its conditions, but is skipped when the database does not support partial indexes (MySQL) or when the conditions are more than a plain `where` on the model's own table (such as `order`, joins, subqueries, casts, function calls such as `CURRENT_TIMESTAMP`, comments, date or time literals (such as a `1.day.ago` cutoff, which the index would freeze), or literals with backslash or dollar quoting).

## Scoping auto-correction to specific checkers

Pair `--autofix` with `--only-checkers=LIST` to restrict auto-correction to a comma-separated list of checker class names. Offenses from every other checker are left untouched.

```bash
# Fix only ColumnPresenceChecker offenses:
$ bundle exec database_consistency --autofix --only-checkers=ColumnPresenceChecker

# Fix ColumnPresenceChecker and NullConstraintChecker offenses:
$ bundle exec database_consistency -f --only-checkers=ColumnPresenceChecker,NullConstraintChecker
```

Names must match the checker class name exactly (e.g. `ColumnPresenceChecker`, not `column_presence_checker`). Unknown names are rejected before any checks run, with a non-zero exit code and a list of the valid names. `--only-checkers` on its own (without `--autofix`) also exits with an error.
