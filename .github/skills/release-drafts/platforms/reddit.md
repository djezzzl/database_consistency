# Reddit (r/ruby and r/rails)

Redditors dislike promotion and spot it fast. A post earns attention by teaching something and inviting criticism.

- Write two different drafts. r/ruby: the Ruby and tooling angle (how the check works, edge cases). r/rails: the
  Rails app angle (what goes wrong in production schemas, the migration it writes).
- Disclose affiliation in the first two sentences, naturally, e.g. "I maintain database_consistency, a gem that ...".
- Title: specific and plain, no clickbait, no "[Release]" or version number as the main point.
- Body in Markdown: the problem, a real example (code block), what the gem does now, its limitations, and how to try it.
- End by asking for specific feedback (false positives, schemas it misses), not for upvotes or stars.
- No made-up experiences ("at my last job we lost data...") unless they appear in a source.
- In `sources.md`, remind the maintainer to check each subreddit's current self-promotion rules and flair before
  posting, and not to cross-post the same text.

Format of `reddit-ruby.md` and `reddit-rails.md`: first line `Title: ...`, a blank line, then the body.
