# frozen_string_literal: true

require 'open3'

RSpec.describe 'Release promotion generation', sqlite: true, mysql: true, postgresql: true do
  it 'passes the isolated generation and workflow contract tests' do
    output, status = Open3.capture2e('node', '--test', 'spec/release_promotion_test.cjs')
    expect(status.success?).to be(true), output
  end
end
