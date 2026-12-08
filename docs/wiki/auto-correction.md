The tool has an auto-correction option supported. You can run it with the following command:

```bash
$ bundle exec database_consistency -f
```

Offenses that cannot be fixed automatically are listed as skipped, with the reason when there is one.

## Uniqueness validations with conditions

A uniqueness validation with `conditions` needs a partial unique index (`where:`), not a full one, which would reject rows the validation allows. Autofix renders the conditions to SQL once, when it generates the migration, so a condition that depends on time or runtime state (such as `Current` attributes) would be frozen in the index. That is why these offenses are skipped by default, with a message naming the opt-in. After checking the conditions are static, opt in with the command line flag:

```bash
$ bundle exec database_consistency --autofix --autofix-partial-indexes
```

or in the configuration:

```yaml
DatabaseConsistencySettings:
  autofix_partial_indexes: true
```

Even with the opt-in, the fix is skipped when the database does not support partial indexes (MySQL) or when the conditions are more than a plain `where` on the model's own table (such as `order`, joins, subqueries, casts, function calls such as `CURRENT_TIMESTAMP`, comments, date or time literals such as a `1.day.ago` cutoff, or literals with backslash or dollar quoting). Generated migrations carry a note to review the rendered conditions.

## Scoping auto-correction to specific checkers

Pair `--autofix` with `--only-checkers=LIST` to restrict auto-correction to a comma-separated list of checker class names. Offenses from every other checker are left untouched.

```bash
# Fix only ColumnPresenceChecker offenses:
$ bundle exec database_consistency --autofix --only-checkers=ColumnPresenceChecker

# Fix ColumnPresenceChecker and NullConstraintChecker offenses:
$ bundle exec database_consistency -f --only-checkers=ColumnPresenceChecker,NullConstraintChecker
```

Names must match the checker class name exactly (e.g. `ColumnPresenceChecker`, not `column_presence_checker`). Unknown names are rejected before any checks run, with a non-zero exit code and a list of the valid names. `--only-checkers` on its own (without `--autofix`) also exits with an error.

## Multiple databases

Each migration is written for the database that owns the table it changes. On Rails 6.0+, it goes to the first `migrations_paths` entry of that database in `config/database.yml` (as `rails generate migration --database` does), and its version follows the migrations already there. The directory is created when missing. Databases without `migrations_paths` use the application's migrations path (`db/migrate` by default). Replicas and databases with `database_tasks: false` are skipped with a message, because Rails does not migrate them.

Older Rails versions don't support per-database migrations paths, so all migrations go to the application's migrations path.
