After checking out the repo, run `bundle install` to install dependencies. You need to have installed and running `postgresql` and `mysql`. And for each adapter manually create a database called `database_consistency_test` accessible by your local user.

## MySQL

`user` is your local user from `$whoami` command

```sql
mysql -uroot --password
mysql> CREATE DATABASE database_consistency_test;
mysql> CREATE USER user@localhost IDENTIFIED BY '';
mysql> GRANT ALL PRIVILEGES ON database_consistency_test.* TO user@localhost;
```

## PostgreSQL

```bash
$ psql postgres
postgres=# CREATE DATABASE database_consistency_test;
```

Then, run `DATABASE=adapter_name bundle exec rspec` to run the tests for the specified database. Available options are:

```
mysql
postgresql
sqlite
```

Default is `sqlite`.

To install this gem onto your local machine, run `bundle exec rake install`.

## Releasing to RubyGems.org

### One-time setup

1. Sign in to RubyGems.org as an owner of [`database_consistency`](https://rubygems.org/gems/database_consistency).
   Open the gem's **Trusted publishers** settings and add a **GitHub Actions** publisher.
2. Set **Repository owner** to `djezzzl`, **Repository name** to `database_consistency`, and
   **Workflow filename** to `release.yml`. Leave **Environment** blank; the workflow does not use a GitHub environment.
3. After the new workflow is on `master` and the publisher is configured, delete `RUBYGEMS_API_KEY` from
   the GitHub repository's **Settings → Secrets and variables → Actions → Repository secrets**.
   The workflow now authenticates with a short-lived token issued through OIDC.

### Run a release

Put release notes under `### Unreleased` (or `### [Unreleased]`) in `CHANGELOG.md` on `master`.
As `djezzzl`, open **Actions → Release → Run workflow**, select `master`, and enter the `X.Y.Z` version.
The workflow runs RuboCop, commits the version and dated changelog heading, and publishes the gem.
It skips the upload if that exact version is already on RubyGems.org.

If publication fails after a commit or tag was pushed, run the workflow again with the same version.
To recover the interrupted `3.1.5` release, enter `3.1.5` after completing the one-time setup.
The workflow will stamp the changelog on `master` and publish from the existing `v3.1.5` tag without moving it.
Keeping the tag intact ensures the gem is built from the same commit that users may already have fetched.
