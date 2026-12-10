# frozen_string_literal: true

# Checks X (Twitter) thread drafts against the 280 weighted-character limit.
# Usage: ruby x_length.rb x.md   (posts separated by lines containing only ---)
module XLength
  LIMIT = 280
  URL_WEIGHT = 23
  LIGHT_RANGES = [0..4351, 8192..8205, 8208..8223, 8242..8247].freeze
  EMOJI_PARTS = [0x200D, 0x20E3, 0xFE0F].freeze
  EMOJI_RANGES = [0x2600..0x27BF, 0x1F000..0x1FAFF].freeze
  URL = %r{(?:https?://|\b(?:[a-z0-9-]+\.)+(?:com|org|net|io|dev|co|ly|me|edu|gov|app|ai)\b)\S*?(?=[.,!?;:)\]'"]*(?:\s|\z))}i.freeze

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
    return 2 if emoji?(grapheme)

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
