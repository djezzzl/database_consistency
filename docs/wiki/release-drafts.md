# Release drafts (maintainers)

The repository ships a Copilot agent skill, [`release-drafts`](../../.github/skills/release-drafts/SKILL.md), that
writes promotion drafts for a released version: a LinkedIn post, an X thread, posts for r/ruby and r/rails, and a
long-form Medium article (or an outline when the release does not support one).

The drafts are built from the version's `CHANGELOG.md` section, the commits since the previous tag, and the pull
requests and issues in that range. Nothing is posted, committed or published: you review and post them yourself.

## Usage

In a Copilot session on this repository (GitHub Copilot app, Copilot CLI, or Copilot cloud agent), ask:

```
/release-drafts 3.1.4
```

Omit the version to use the latest released tag. No tokens, secrets or workflow setup are needed; the session's own
GitHub access is used read-only.

The drafts are saved in the session's files when the environment has them, otherwise in the git-ignored
`tmp/release-drafts/<version>/` folder, and are also printed in the reply. A cloud agent session may still open an
empty pull request; close it.

## What to check before posting

- `sources.md` maps each claim to its source and lists anything not verified.
- Read the current rules and self-promotion policy of each subreddit.
- Edit the drafts in your own words; they are a starting point.

Platform and voice guidance lives next to the skill (`voice.md`, `platforms/`). Update it there when you learn what
works for your audience.
