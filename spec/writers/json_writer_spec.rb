# frozen_string_literal: true

require 'json'
require 'stringio'

RSpec.describe DatabaseConsistency::Writers::JsonWriter, :sqlite, :mysql, :postgresql do
  it 'uses only the report contract without requiring to_h or serializing custom attributes' do
    report = Struct.new(:checker_name, :table_or_model_name, :column_or_attribute_name,
                        :status, :error_slug, :error_message, :private_data).new(
                          'CustomChecker', 'widgets', nil, :warning, nil, nil, Object.new
                        )
    report.singleton_class.undef_method(:to_h)
    output = StringIO.new

    described_class.write([report], output: output)

    expect(JSON.parse(output.string)).to eq(
      'version' => 1, 'errors' => [], 'findings' => [{
        'checker_name' => 'CustomChecker', 'table_or_model_name' => 'widgets',
        'column_or_attribute_name' => nil, 'status' => 'warning', 'error_slug' => nil, 'error_message' => nil
      }]
    )
  end

  it 'exports malformed finding text as valid UTF-8 while preserving valid characters' do
    report = DatabaseConsistency::Report.new(
      checker_name: 'CustomChecker', table_or_model_name: 'widgets', column_or_attribute_name: nil,
      status: :fail, error_slug: :custom_issue, error_message: "bad \xFF message"
    )
    output = StringIO.new

    described_class.write([report], output: output)

    expect(JSON.parse(output.string).fetch('findings').first.fetch('error_message')).to eq("bad \uFFFD message")
  end

  it 'converts execution-error text from its declared encoding to UTF-8' do
    output = StringIO.new
    error = RuntimeError.new("caf\xE9".dup.force_encoding(Encoding::ISO_8859_1))

    described_class.write([], errors: [error], output: output)

    expect(JSON.parse(output.string).fetch('errors').first.fetch('message')).to eq("caf\u00E9")
  end
end
