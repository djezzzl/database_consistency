# Voice

The drafts go out under the maintainer's name, so they must read like he wrote them: a Ruby developer explaining a
change he made, plainly and with specifics. Match the tone of `CHANGELOG.md` and `README.md`: direct, concrete, no
marketing language.

## Write like this

- First person, as the maintainer: "I added", "this release fixes", "I'd like feedback on". Use "we" only for the
  project and its contributors.
- Start with the problem a developer actually hits, in one or two sentences. Then the change. Then how to try it.
- Name real things: checker names, flags, migration code, database names, PR numbers.
- Show, don't describe: a command, a snippet of a model and migration, real output.
- Vary sentence length. Some short. Some longer ones that carry the detail of what changed and why.
- Say what it does not do. Limitations make the rest believable.
- End with one plain ask, if any: try it, report false positives, or review the PR.

## Anti-AI-tells checklist

Fix the draft if any of these is true:

- [ ] It contains a hype or filler phrase: "excited to announce", "thrilled", "game-changer", "supercharge",
      "unlock", "elevate", "seamless", "robust", "powerful", "delve", "dive in", "in today's fast-paced world",
      "level up", "take it to the next level", "a testament to", "whether you're X or Y".
- [ ] It uses the "It's not just X, it's Y" construction, or groups adjectives in threes.
- [ ] It opens with a rhetorical question ("Ever wondered...?") or a definition ("Database consistency is...").
- [ ] Bullets start with emoji, or there is more than one emoji in the whole draft.
- [ ] It uses Unicode bold or italic letters, or more than three hashtags.
- [ ] Every paragraph or sentence has roughly the same length.
- [ ] Em dashes appear more than once per draft.
- [ ] It summarizes itself at the end ("In summary", "Overall", "In conclusion").
- [ ] It ends with an engagement-bait question ("What do you think? 👇", "Agree?").
- [ ] A sentence would still be true of any other gem. Replace it with something specific to this release.
- [ ] A number, quote, result or story has no source in `sources.md`.
- [ ] It does not say what the gem is, how to install it, or where to find it.
