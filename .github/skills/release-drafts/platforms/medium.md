# Medium

Medium is for one substantive technical article, not a release announcement. The release is the hook; the article
teaches a problem that Rails developers have whether or not they use the gem.

- Shape: a problem-driven tutorial or case study, about 1,200 to 2,000 words. For example: why a uniqueness
  validation with `conditions` needs a partial unique index, how to write one, and where it cannot work.
- Structure: a title naming the problem; the failure in a real Rails app (model, schema, what goes wrong); how to fix
  it by hand; how the gem detects and fixes it; limitations and edge cases; how to install and run it.
- Code: models, migrations and commands taken from docs, specs or PRs at the tag, or run by you. Put
  the line `_Illustrative example, not run._` under any snippet you could not verify, and list it in `sources.md`.
- Never invent results, timings or incident stories.
- Credit contributors where their change appears.
- Suggest up to five Medium topics (e.g. Ruby on Rails, PostgreSQL, Databases, Ruby, Software Engineering).

If the release has no change with enough substance for such an article, write an outline instead: the angle, the
sections, and what evidence is missing. Say so at the top of `medium.md`.

Format of `medium.md`: Markdown with the title as `# Title`, then the article, then `Topics: ...`.
