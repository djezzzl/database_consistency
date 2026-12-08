## First run

1. [Install](installation.md) the gem and run `bundle exec database_consistency install`.
2. Prepare the database the audit will read. The tool inspects the schema of the database for the current `RAILS_ENV` (`development` by default). Audit an up-to-date development or test database as is; run `bin/rails db:schema:load` only against a fresh or disposable one, because it recreates tables and erases their data. Do not point the audit at production: it only reads the schema and needs no production data or access.
3. Run the audit. It exits with `1` if any check fails.
4. Fix the issues, or postpone the existing ones with a [TODO file](generate-todo.md) (`-g`) and fix them gradually.
5. Add the audit to CI (see below). Run `bundle exec database_consistency -f` to [auto-generate migrations](auto-correction.md) for fixable issues. Review them before committing: they are only written to `db/migrate` and never run for you.

## Audit

In order to run the audit, please run:

```bash
$ bundle exec database_consistency
```

You can check available options by running:

```bash
$ bundle exec database_consistency -h
```

## GitHub Actions

A minimal job that fails the pull request when the audit finds issues:

```yaml
name: Database consistency
on: pull_request
jobs:
  database_consistency:
    runs-on: ubuntu-latest
    env:
      RAILS_ENV: test
    steps:
      - uses: actions/checkout@v4
      - uses: ruby/setup-ruby@v1
        with:
          bundler-cache: true # add `ruby-version: '3.3'` (your version) unless the repository has a .ruby-version file
      - run: bundle exec rails db:schema:load
      - run: bundle exec database_consistency
```

Add `-c .database_consistency.todo.yml` to the last command if you [generated a TODO file](generate-todo.md) (one `-c` per TODO file, including numbered ones). If your application doesn't use SQLite, also provide the database service your CI uses for tests.
