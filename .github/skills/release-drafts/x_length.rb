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
  # Links whose host ends in one of these are counted as 23; X links them whatever the name in front. t.co links
  # have their own rules and fall back to the bare-name count.
  TLDS = 'com|org|net|io|dev|app|co|me|ly|gov|edu|ai'
  # Characters X keeps inside a link path or query, minus parentheses, which only count when balanced.
  BODY_CHAR = "[A-Za-z0-9!*';:=+,.$/%#\\[\\]_~&|@?-]"
  BODY = "(?:\\(#{BODY_CHAR}*\\)|(?!https?://)#{BODY_CHAR})*?"
  # X does not end a link on the other characters; they are counted as text after it.
  BODY_END = "(?=[^A-Za-z0-9_=#/\\s-]*?(?:(?=https?://)|(?!#{BODY_CHAR}|\\()))"
  LINK = Regexp.new(
    "(?<![A-Za-z0-9@$#\uFF20\uFF03])https?://(?!t\\.co\\b)(?:[a-z0-9-]+\\.)+(?:#{TLDS})(?![a-z0-9@+-])(?::[0-9]+)?" \
    "(?:[/?]#{BODY}#{BODY_END})?",
    Regexp::IGNORECASE
  )
  # X's domain characters: anything but ASCII punctuation (other than - and _), spaces, directional marks and
  # noncharacters. Emoji and symbols are allowed.
  DOMAIN_CHAR = '[^\\s\\u0085\\u00A0\\u1680\\u180E\\u2000-\\u200A\\u2028\\u2029\\u202F\\u205F\\u3000' \
                '\\u061C\\u200E\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF\\uFFFE\\uFFFF' \
                '!"#$%&\'()*+,./:;<=>?@\\[\\\\\\]^`{|}~]'
  # Anything X might link without a protocol contains `name.xx`, possibly starting mid-word. Such a link is at least
  # 4 characters and counts as 23, so 19 is added per candidate. This overcounts code and email addresses.
  BARE_LINK_EXTRA = 19
  BARE_CANDIDATE = Regexp.new("#{DOMAIN_CHAR}+\\.\\p{L}{2}")

  module_function

  def posts(text)
    text.split(/^---[ \t\r]*$/, -1).map(&:strip)
  end

  def weight(post)
    post = post.unicode_normalize(:nfc)
    links = post.scan(LINK).size
    text = post.gsub(LINK, ' ')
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
