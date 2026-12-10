# frozen_string_literal: true

# Checks X (Twitter) thread drafts against the 280 weighted-character limit.
# Usage: ruby x_length.rb x.md   (posts separated by lines containing only ---)
#
# Every rule errs on the high side, so a post that passes also fits on X. It may reject a post X would accept.
module XLength
  LIMIT = 280
  URL_WEIGHT = 23
  LIGHT_RANGES = [0..4351, 8192..8205, 8208..8223, 8242..8247].freeze
  # Light code points that X may count as an emoji on their own.
  EMOJI_LIGHT = [0xA9, 0xAE].freeze
  # X's domain characters: anything but its punctuation list (which leaves out " and `), spaces, directional
  # marks and noncharacters. Emoji and symbols are allowed, and - and _ are kept as X allows them inside names.
  DOMAIN_CHAR = '[^\\s\\u0085\\u00A0\\u1680\\u180E\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000' \
                '\\u061C\\u200E\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF\\uFFFE\\uFFFF' \
                '!#$%&\'()*+,./:;<=>?@\\[\\\\\\]^{|}~]'
  # Only links of this narrow shape count as 23: at the start of the text or after whitespace (X may swallow a link
  # glued to other text), a valid host ending in a common TLD, then an optional plain path (balanced parentheses
  # allowed after a letter, digit or _) that ends where X would end it. A query, port or fragment is counted as text
  # after the link, and so are t.co links, which have their own rules.
  TLDS = 'com|org|net|io|dev|app|co|me|ly|gov|edu|ai'
  # ASCII only and lowercase only: Unicode case folding would let `ſ` stand for `s`.
  HOST_LABEL = '[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?'
  PATH_CHAR = '[A-Za-z0-9_./-]'
  # The host must end here: X would read a longer host and might reject it.
  HOST_END = "(?![@+]|#{DOMAIN_CHAR}|\\.#{DOMAIN_CHAR})"
  LINK = Regexp.new(
    "(?<!\\S)https?://(?!t\\.co\\b)(?:#{HOST_LABEL}\\.)+(?:#{TLDS})" \
    "#{HOST_END}(?:/(?:#{PATH_CHAR}|(?<=[A-Za-z0-9_])\\(#{PATH_CHAR}+\\))*(?<=[A-Za-z0-9_/)-]))?"
  )
  # X counts longer links as text. The whole run up to the next space is measured, since X may read further.
  MAX_LINK_LENGTH = 4000
  # Anything X might link without a protocol contains `name.xx`, possibly starting mid-word. Such a link is at least
  # 4 characters and counts as 23, so 19 is added per candidate. This overcounts code and email addresses.
  BARE_LINK_EXTRA = 19
  BARE_CANDIDATE = Regexp.new("#{DOMAIN_CHAR}+\\.\\p{L}[\\p{L}\\p{M}]")

  module_function

  def posts(text)
    text.split(/^---[ \t\r]*$/, -1).map(&:strip)
  end

  def weight(post)
    post = post.unicode_normalize(:nfc)
    links = 0
    text = post.gsub(LINK) do |link|
      next link if link.length + post[Regexp.last_match.end(0), MAX_LINK_LENGTH + 1][/\A\S*/].length > MAX_LINK_LENGTH

      links += 1
      ' '
    end
    text_weight(text) - links + (links * URL_WEIGHT) + (text.scan(BARE_CANDIDATE).size * BARE_LINK_EXTRA)
  end

  # Code point by code point: X counts a recognized emoji sequence as 2, never more than its code points.
  def text_weight(text)
    text.each_codepoint.sum { |codepoint| light?(codepoint) ? 1 : 2 }
  end

  def light?(codepoint)
    !EMOJI_LIGHT.include?(codepoint) && LIGHT_RANGES.any? { |range| range.cover?(codepoint) }
  end

  def check(text)
    posts = posts(text)
    report = posts.each_with_index.map do |post, index|
      [index + 1, post.empty? ? 0 : weight(post), !post.empty? && weight(post) <= LIMIT]
    end
    [report, !report.empty? && report.all?(&:last)]
  end
end

if $PROGRAM_NAME == __FILE__
  abort 'Usage: ruby x_length.rb FILE' unless ARGV.size == 1

  report, ok = XLength.check(File.read(ARGV[0], encoding: 'UTF-8'))
  report.each { |number, weight, valid| puts "Post #{number}: #{weight}/#{XLength::LIMIT}#{' TOO LONG OR EMPTY' unless valid}" }
  exit(ok ? 0 : 1)
end
