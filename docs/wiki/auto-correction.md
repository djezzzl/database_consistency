The tool has an auto-correction option supported. You can run it with the following command:

```bash
$ bundle exec database_consistency -f
```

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

Without `--autofix`, `--only-checkers=LIST` runs only the listed checkers; the other checkers are not run at all. A `Limited audit` notice is printed before the audit results, because a clean result then covers only the listed checkers. The exit status is unchanged: non-zero if a selected checker reports an offense or a check raises an error. Without the option every enabled checker runs.

```bash
$ bundle exec database_consistency --only-checkers=ColumnPresenceChecker,NullConstraintChecker
```
