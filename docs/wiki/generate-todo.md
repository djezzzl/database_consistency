You can add the gem to your CI as soon as you install it. In order to postpone existing issues and slowly fix them, you can generate a TODO file automatically.

```bash
$ bundle exec database_consistency -g
```

This command will generate a `.database_consistency.todo.yml` file that will have disabled existing issues. If that file already exists, the next free name (`.database_consistency.todo1.yml`, ...) is used instead. The command exits with `0` even when issues are found.

_Note: Only `.database_consistency.yml` is loaded automatically. You have to explicitly pass the TODO file to the runner (`-c`) if you want it to be used._

```bash
$ bundle exec database_consistency -c .database_consistency.todo.yml
```

Commit the file. With it loaded, the audit passes until a new issue appears, so CI fails only for new problems. To refresh the baseline after fixing some issues, remove the file and generate it again, or pass existing configurations to get only the new failures in a new file:

```bash
$ bundle exec database_consistency -g -c .database_consistency.todo.yml
```
