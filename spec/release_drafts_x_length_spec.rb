# frozen_string_literal: true

require_relative '../.github/skills/release-drafts/x_length'

RSpec.describe XLength, sqlite: true do
  it 'counts https links as 23 characters' do
    long_url = "https://github.com/djezzzl/database_consistency/blob/master/#{'a' * 100}"

    expect(described_class.weight("See #{long_url}")).to eq(4 + 23)
    expect(described_class.weight('see https://en.wikipedia.org/wiki/Ruby_(programming_language) now')).to eq(31)
    expect(described_class.weight('(see https://github.com/a)')).to eq(1 + 4 + 23 + 1)
  end

  it 'ends links where X does' do
    expect(described_class.weight('https://example.com/🙂')).to eq(23 + 2)
    expect(described_class.weight('https://example.com https://example.org')).to eq(23 + 1 + 23)
    expect(described_class.weight('https://example.com,https://example.org')).to be >= 47
    expect(described_class.weight('https://example.com#top')).to eq(23 + 4)
    expect(described_class.weight('xhttps://example.com')).to eq(20 + 19)
    expect(described_class.weight('https://a.com/?(foo)')).to eq(23 + 6)
    expect(described_class.weight("https://a.com/!?#{'a' * 280}")).to be > 280
    expect(described_class.weight("https://-a.com/#{'a' * 280}")).to be > 280
    expect(described_class.weight("https://a.com/#{'a' * 5000}")).to be > 280
    expect(described_class.weight("https://example.com/#{'a' * 3980}?#{'b' * 100}")).to be > 280
    expect(described_class.weight("http\u017F://example.com/#{'a' * 261}")).to be > 280
    expect(described_class.weight("\uFEFFhttps://example.com/#{'a' * 260}")).to be > 280
    expect(described_class.weight("https://#{'a' * 63}.com.#{'b' * 64}.com/#{'c' * 160}")).to be > 280
    expect(described_class.weight('HTTPS://`.uk')).to be >= 23
    expect(described_class.weight("https://a_b.com/https://a.com/#{'a' * 251}")).to be > 280
    expect(described_class.weight("https://a.com/.(#{'a' * 255})")).to be > 280
  end

  it 'never counts a bare name that X may link below 23' do
    expect(described_class.weight('a 1.day.ago cutoff')).to eq(18 + 19 + 19)
    expect(described_class.weight('ApplicationRecord.connection')).to eq(28 + 19)
    expect(described_class.weight('rubygems.org')).to eq(12 + 19)
    expect(described_class.weight('https://❤.day')).to eq(14 + 19)
    expect(described_class.weight('t.co/abc')).to eq(8 + 19)
    expect(described_class.weight('a.कॉम')).to eq(5 + 19)
  end

  it 'counts CJK characters and emoji code points as two' do
    expect(described_class.weight('日本')).to eq(4)
    expect(described_class.weight("漢\u0301")).to eq(3)
    expect(described_class.weight("x\u2603\uFE0E y")).to eq(7)
    expect(described_class.weight("\u{1F44D}\u0301")).to eq(3)
    expect(described_class.weight("\u2603\u200D\u2603")).to eq(5)
    expect(described_class.weight('©')).to eq(2)
  end

  it 'rejects threads with an empty or overlong post' do
    expect(described_class.check("ok\n---\n#{'a' * 280}").last).to be(true)
    expect(described_class.check("ok\n---\n#{'a' * 281}").last).to be(false)
    expect(described_class.check("ok\n---\n").last).to be(false)
    expect(described_class.check("ok\r\n---\r\nok").first.size).to eq(2)
  end
end
