# frozen_string_literal: true

require 'tmpdir'

RSpec.describe DatabaseConsistency::RescueError, :sqlite, :mysql, :postgresql do
  def error
    1 / 0
  rescue StandardError => e
    e
  end

  around do |example|
    Dir.mktmpdir('database-consistency-rescue') do |directory|
      Dir.chdir(directory) { example.run }
    end
  ensure
    # The collector is process-wide; drop it so later in-process audits start clean.
    described_class.instance_variable_set(:@singleton, nil)
  end

  it 'records the error with its debug context in a report file' do
    expect do
      DatabaseConsistency::DebugContext.with(model: 'User', checker: 'NullConstraintChecker') do
        described_class.call(error)
      end
    end.to output(/Some checks failed with an error.*Attach the generated file: database_consistency_\S+\.txt/m)
      .to_stdout

    expect(described_class.errors).to contain_exactly(an_instance_of(ZeroDivisionError))
    report = File.read(Dir['database_consistency_*.txt'].first)
    expect(report).to include('<===begin===>', 'model: User', 'checker: NullConstraintChecker',
                              'divided by 0', '<===end===>')
  end
end
