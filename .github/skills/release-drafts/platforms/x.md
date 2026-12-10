# X (Twitter)

Audience: Ruby developers scrolling fast. A thread of 3 to 6 posts.

- Every post must fit 280 weighted characters: links count as 23 whatever their length, and CJK characters and emoji
  count as 2. `x_length.rb` checks this. Write every link with `https://`.
- X turns any `name.tld` into a link, including code such as `1.day.ago` (`.day` is a real domain) or `README.md`.
  The checker adds 19 for every bare `name.xx`, so write links with `https://` and prefer plain words over dotted
  code.
- Post 1 stands alone: the problem and what the release does about it, in concrete terms. No "🧵", no "1/".
- Middle posts: one idea each. A one-line command or a short before/after (as plain text) works well.
- Credit contributors with their X handle only if you found it in their GitHub profile; otherwise use their name.
- Last post: what the gem is, the install line or repository link, and the PR or changelog link.
- No hashtags, or one (`#rails` or `#ruby`) at most.

Format of `x.md`: posts separated by a line containing only `---`, nothing else in the file.
