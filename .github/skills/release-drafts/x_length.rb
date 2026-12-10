# frozen_string_literal: true

# Checks X (Twitter) thread drafts against the 280 weighted-character limit.
# Usage: ruby x_length.rb x.md   (posts separated by lines containing only ---)
module XLength
  LIMIT = 280
  URL_WEIGHT = 23
  LIGHT_RANGES = [0..4351, 8192..8205, 8208..8223, 8242..8247].freeze
  EMOJI_PARTS = [0x200D, 0x20E3, 0xFE0F].freeze
  EMOJI_RANGES = [0x2600..0x27BF, 0x1F000..0x1FAFF].freeze
  TEXT_STYLE = 0xFE0E
  TRAILING = %q{(?=[.,!?;:)\]'"]*(?:\s|\z))}
  # Balanced parentheses stay in a link, as in Wikipedia URLs.
  LINK_BODY = '(?:\([^\s()]*\)|\S)*?'
  # X links any bare name ending in a real top-level domain (`1.day` in `1.day.ago` is one). Without the full list,
  # treat every shortest `name.letters` as a link so posts are never undercounted. A domain right after "@" is part
  # of an email address, which X does not shorten.
  BARE_DOMAIN = '(?<![@\w.-])[a-z0-9-]+(?:\.[a-z0-9-]+)*?\.[a-z]{2,}(?![a-z0-9-])'
  URL = Regexp.new(
    "https?://#{LINK_BODY}#{TRAILING}|#{BARE_DOMAIN}(?:[/?#]#{LINK_BODY}#{TRAILING})?", Regexp::IGNORECASE
  )

  module_function

  def posts(text)
    text.split(/^---[ \t\r]*$/, -1).map(&:strip)
  end

  def weight(post)
    post = post.unicode_normalize(:nfc)
    urls = post.scan(URL).size
    post.gsub(URL, '').scan(/\X/).sum { |grapheme| grapheme_weight(grapheme) } + urls * URL_WEIGHT
  end

  def grapheme_weight(grapheme)
    # X counts a text-style variation selector after an emoji separately.
    return 2 + (2 * grapheme.each_codepoint.count(TEXT_STYLE)) if emoji?(grapheme)

    grapheme.each_codepoint.sum { |codepoint| light?(codepoint) ? 1 : 2 }
  end

  def emoji?(grapheme)
    EMOJI_RANGES.any? { |range| range.cover?(grapheme.ord) } ||
      grapheme.each_codepoint.any? { |codepoint| EMOJI_PARTS.include?(codepoint) }
  end

  def light?(codepoint)
    LIGHT_RANGES.any? { |range| range.cover?(codepoint) }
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
