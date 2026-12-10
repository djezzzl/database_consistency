# frozen_string_literal: true

require_relative '../.github/skills/release-drafts/x_length'

RSpec.describe XLength, sqlite: true do
  it 'counts every link as 23 characters, bare domains included' do
    long_url = "https://github.com/djezzzl/database_consistency/blob/master/#{'a' * 100}"

    expect(described_class.weight("See #{long_url}")).to eq(4 + 23)
    expect(described_class.weight('rubygems.org')).to eq(23)
    expect(described_class.weight('See rubygems.org.')).to eq(4 + 23 + 1)
    expect(described_class.weight('bit.ly/abcde')).to eq(23)
    expect(described_class.weight('see https://en.wikipedia.org/wiki/Ruby_(programming_language) now')).to eq(31)
    expect(described_class.weight('(see https://github.com/a)')).to eq(1 + 4 + 23 + 1)
    expect(described_class.weight('a 1.day.ago cutoff')).to eq(2 + 23 + 4 + 7)
  end

  it 'does not count email addresses as links' do
    expect(described_class.weight('mail me@example.com ok')).to eq(22)
  end

  it 'counts CJK characters and emoji as two' do
    expect(described_class.weight('日本')).to eq(4)
    expect(described_class.weight('👍🏽')).to eq(2)
    expect(described_class.weight('1️⃣')).to eq(2)
    expect(described_class.weight('©️')).to eq(2)
    expect(described_class.weight("漢\u0301")).to eq(3)
    expect(described_class.weight("x\u2603\uFE0E y")).to eq(7)
  end

  it 'rejects threads with an empty or overlong post' do
    expect(described_class.check("ok\n---\n#{'a' * 280}").last).to be(true)
    expect(described_class.check("ok\n---\n#{'a' * 281}").last).to be(false)
    expect(described_class.check("ok\n---\n").last).to be(false)
    expect(described_class.check("ok\r\n---\r\nok").first.size).to eq(2)
  end
end
