# Release promotion drafts

The **Release** workflow calls **Release promotion drafts** after `rake release`
succeeds. It does not depend on a tag event (tags pushed by `GITHUB_TOKEN` do not
reliably start another workflow). The draft job has read-only repository access;
it cannot publish gems, open issues or post to social platforms.

## Generate drafts for an existing release

As `djezzzl`, open **Actions > Release promotion drafts > Run workflow**, select
`master`, and optionally enter a stable version such as `3.1.4`. Leave it blank
for the highest stable version actually published on RubyGems, not a local
version, unreleased changelog heading, GitHub Release or newest tag.

Only the repository owner on `master` is accepted, including re-run actors.
Other actors and refs fail authorization before source selection or AI access.
The version must exist on RubyGems, have a matching `vVERSION` git tag and agree
with the tagged version file. Source documentation/examples come from that tag,
never from an executable checkout of released code. Only that version's
changelog section is used. Historical tags such as `v3.1.4` lack a numbered
heading: in that case the exact numbered section at the checked-out master
revision is used with a separate immutable proof URL. No `Unreleased` text is
substituted. `sources.json` records both revisions and the source material.
For a just-published requested version, RubyGems visibility is checked up to four
times with bounded 5/10/15-second delays; persistent lookup or source failures
fail visibly rather than inventing release evidence.

Download the `release-promotion-RUN_ID-ATTEMPT` artifact from the run. It contains
`linkedin.md`, `x.md`, `reddit.md` (r/ruby and r/rails), `medium.md` and
`sources.json`, retained for **14 days**. Draft text is not printed to logs or
the job summary. Artifacts in a public repository are **less discoverable, not
private**: anyone with appropriate public-repository access can download them.
Never put private information in source material or drafts.

## AI setup (opt-in; not configured automatically)

No new paid service is required. Copilot inference does consume the token
owner's existing Copilot allowance; it is **not unlimited/free inference**.
There is deliberately no GitHub Models, provider-key or paid-default fallback.
GitHub Models, including its inference API, was retired on July 30, 2026.

The supported integration is the pinned GitHub Copilot CLI `1.0.119`. Before
enabling it, the owner must:

1. Confirm their account has Copilot CLI access, an allowed explicitly selected
   model and sufficient included allowance. Organization policies may restrict
   model access. A Copilot subscription alone does not grant an Actions job
   authentication. This personal repository does not assume the separately
   policy-gated organization `GITHUB_TOKEN` integration is available.
2. Keep additional paid usage disabled / budget at **$0** in GitHub billing.
   Do not enable billing for this workflow. CLI `--max-ai-credits 30` adds a
   **soft** session limit (minimum supported value, approximately $0.30 of
   allowance); an in-flight response may exceed it. It is not a hard no-charge
   guarantee. If a $0 additional-usage budget and entitlement cannot be
   established, leave AI disabled.
3. Personally create a fine-grained PAT owned by their account with the
   **Copilot Requests** account permission and minimal repository access. Do
   not extract a token from a local CLI/keychain or reuse a personal OAuth
   credential. Classic PATs are unsupported.
4. Store it as the Actions repository secret `PROMOTION_COPILOT_TOKEN`. Set
   Actions variables `PROMOTION_MODEL` to an entitled model ID, and
   `PROMOTION_AI_APPROVED` to exactly `true` only after confirming the preceding
   cost and entitlement conditions. No credentials are needed for social sites.

Without all three settings, the job uploads **SOURCE-ONLY TEMPLATE - NOT
AI-GENERATED** files and **fails visibly** with a setup message. These are
changelog-based writing aids, not finished AI-quality posts. If inference,
quota, authentication or content validation fails, source-only files remain
available and the job stays failed. Raw model responses and CLI diagnostics
are not logged or uploaded. There is no automatic model switch or paid retry.
CLI installation failures also fail visibly; the generator still attempts
source-only files. Source-selection or runner setup failures may leave no
artifact because trustworthy source material is unavailable. Successful AI
output is labeled **AI DRAFT - UNREVIEWED**.

The successful `release` job stays green even when `drafts` fails; the overall
workflow can be red to signal the separate marketing failure. **Never re-run
all release jobs to retry drafts**: use the standalone promotion workflow for
the existing version (or re-run failed jobs only). It never republishes a gem.
No live publication or inference is necessary to validate the local code.

## Review before copying anywhere

Project-owned [writing guidance](../../scripts/promotion-guidance.md) focuses on
developer value, concrete version-specific claims and immutable proof links.
Prompts treat source material as untrusted data; Copilot runs outside the
checkout with a disposable home, no model tools, no built-in MCPs or repository
instructions, and only its explicit token in its environment. Captured model
output is parsed as JSON, never executed or interpolated into shell commands.
The prompt travels on stdin, not a process argument; source `@` characters are
JSON-escaped so they cannot become CLI file attachments. Explicit read, write,
shell, URL and memory denials provide a second layer beyond the empty tool list.

The validator checks nonempty bounded text, supplied proof URLs, the exact
opening Reddit disclosure "I maintain database_consistency.", and X's standard
280-character limit with URLs weighted
as 23. Non-ASCII characters are conservatively counted as two after NFC
normalization, so some valid tweets may be rejected rather than exceeding the
limit; thread labels are outside the copyable post text. Check the final text in
X's composer too. It does not mechanically prove that prose claims are true.

Check every claim and citation, tone and formatting. LinkedIn uses readable
plain text and restrained hashtags/CTA. Reddit requires current community
rules, self-promotion policy and flair checks; disclosure is not permission to
post. Medium may honestly return an outline or skip. A full article must have
substance (at least 600 words) and exact source examples explicitly marked
illustrative, not executed or verified. The generator never runs examples;
verify them in an appropriate app before changing that label. Never invent
performance results, anecdotes, endorsements or book citations.

## Skill selection and provenance

No third-party skills/plugins are installed, executed or vendored. The prompt
is original, reviewable project guidance, not a guarantee of engagement.
Candidate references inspected at fixed revisions:

| Candidate | Provenance / license | Recommendation |
| --- | --- | --- |
| [LinkedIn Post Formatter](https://github.com/github/awesome-copilot/tree/8f370402fb85de9ad97e37f55fba273182599041/skills/linkedin-post-formatter) | GitHub awesome-copilot, MIT | Not adopted wholesale: Unicode styling, 5–8 hashtags and unsubstantiated reach claims do not fit this project's accessible, proof-linked technical posts. |
| [Clear Writing](https://github.com/google/zerocopy/tree/425cb29c3680ff3939320294abdb31c1b5890456/skills/clear-writing) | google/zerocopy; repository supplies Apache-2.0, BSD and MIT licenses | Best optional editorial reference for preserving technical meaning and qualifications, especially Medium. Owner selection and applicable file-license review required before installing/copying. |
| [Marketing plugin](https://github.com/anthropics/knowledge-work-plugins/tree/7c79abd1e3d642ae1c56c128d65c9e818d121c33/marketing) | Anthropic knowledge-work-plugins, Apache-2.0 | Broad channel structures can inform review, but customer stories, quotations, outcome metrics and engagement assertions cannot be invented. No plugin installation needed. |

No convincing platform-specific X or Reddit authoring skill was established.
Scrapers and automated commenting tools are not substitutes for writing
guidance. The project guidance covers these platforms directly.

## Official references and local checks

Authentication/cost documentation checked on December 8, 2026:

- [Copilot CLI in Actions](https://docs.github.com/en/copilot/how-tos/copilot-cli/automate-copilot-cli/automate-with-actions)
- [Supported authentication and token types](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/authenticate-copilot-cli)
- [Usage-based billing and included allowance](https://docs.github.com/en/copilot/concepts/billing-and-usage/individuals/billing)
- [Soft session credit limits](https://docs.github.com/en/copilot/how-tos/copilot-cli/use-copilot-cli/set-session-limit)
- [GitHub Models retirement](https://docs.github.com/en/github-models)

Node.js 18+ runs the dependency-free local behavioral tests:

```sh
node --test spec/release_promotion_test.cjs
bundle exec rubocop
bundle exec rspec
```

RSpec includes the Node tests. To prepare source-only files locally without any
AI request, unset the three AI settings and run:

```sh
PROMOTION_VERSION=3.1.4 PROMOTION_OUTPUT=/tmp/promotion-drafts \
  node scripts/release-promotion.cjs
```

An exit status of 1 with the explicit AI setup message is expected in source-only
mode. The RubyGems lookup and git tag/source selection still run. Do not treat
these source-only files or mocked model tests as live AI validation.
