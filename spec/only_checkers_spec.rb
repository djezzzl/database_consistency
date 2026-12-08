# frozen_string_literal: true

RSpec.describe DatabaseConsistency, '.run with only_checkers', :sqlite, :mysql, :postgresql do
  let(:config) { [] }

  before do
    allow(DatabaseConsistency::Helper).to receive(:project_klass?).and_return(true)
    define_database_with_entity do |table|
      table.string :email
      table.string :name
    end

    entity = define_class do |klass|
      klass.validates :email, presence: true
      klass.validates :name, uniqueness: true
    end
    allow(ActiveRecord::Base).to receive(:descendants).and_return([entity])
  end

  after { DatabaseConsistency::RescueError.instance_variable_set(:@singleton, nil) }

  def audit(**opts)
    output = StringIO.new
    code = nil
    original = $stdout
    $stdout = output
    begin
      code = described_class.run(config, **opts)
    ensure
      $stdout = original
    end
    [code, output.string]
  end

  it 'runs every checker by default' do
    code, output = audit

    expect(code).to eq(1)
    expect(output).to include('ColumnPresenceChecker', 'MissingUniqueIndexChecker')
    expect(output).not_to include('Limited audit')
  end

  it 'reports only the selected checkers and announces limited coverage' do
    code, output = audit(only_checkers: %w[ColumnPresenceChecker])

    expect(code).to eq(1)
    expect(output).to include('Limited audit: only ColumnPresenceChecker selected')
    expect(output).to include('ColumnPresenceChecker')
    expect(output).not_to include('MissingUniqueIndexChecker')
    expect(output.index('Limited audit')).to be < output.index('ColumnPresenceChecker fail')
  end

  it 'does not run unselected checkers' do
    expect(DatabaseConsistency::Checkers::MissingUniqueIndexChecker).not_to receive(:new)

    audit(only_checkers: %w[ColumnPresenceChecker])
  end

  it 'exits successfully when the selected checkers pass, even if others would fail' do
    code, output = audit(only_checkers: %w[NullConstraintChecker])

    expect(code).to eq(0)
    expect(output).to include('Limited audit: only NullConstraintChecker selected')
  end

  it 'respects checkers disabled in the configuration' do
    allow_any_instance_of(DatabaseConsistency::Configuration).to receive(:enabled?).and_return(true)
    allow(DatabaseConsistency::Checkers::ColumnPresenceChecker).to receive(:enabled?).and_return(false)

    code, = audit(only_checkers: %w[ColumnPresenceChecker])

    expect(code).to eq(0)
  end

  it 'skips processors that have no selected checker' do
    expect_any_instance_of(DatabaseConsistency::Processors::IndexesProcessor).not_to receive(:check)

    audit(only_checkers: %w[ColumnPresenceChecker])
  end

  it 'still runs processors without registered checkers and keeps only selected reports' do
    report = DatabaseConsistency::Report.new(checker_name: 'ColumnPresenceChecker', table_or_model_name: 'Widget',
                                             column_or_attribute_name: 'code', status: :fail,
                                             error_slug: nil, error_message: nil)
    custom = Class.new(DatabaseConsistency::Processors::BaseProcessor) { define_method(:check) { @emitted || [] } }
    processor = custom.new(DatabaseConsistency::Configuration.new, only_checkers: %w[ColumnPresenceChecker])
    processor.instance_variable_set(:@emitted, [report])

    expect(processor.reports.map(&:table_or_model_name)).to eq(%w[Widget])
    expect(DatabaseConsistency::RescueError).to be_empty
  end

  it 'keeps only the selected checker reports across processors' do
    report = lambda do |name|
      DatabaseConsistency::Report.new(checker_name: name, table_or_model_name: 'Widget',
                                      column_or_attribute_name: 'code', status: :fail,
                                      error_slug: nil, error_message: nil)
    end
    fake = Class.new do
      define_method(:initialize) { |_configuration, **| }
      define_method(:reports) { %w[CustomChecker ColumnPresenceChecker].map(&report) }
    end
    allow(DatabaseConsistency::Processors::BaseProcessor).to receive(:descendants).and_return([fake])

    reports = DatabaseConsistency::Processors.reports(DatabaseConsistency::Configuration.new,
                                                      only_checkers: %w[ColumnPresenceChecker])

    expect(reports.map(&:checker_name)).to eq(%w[ColumnPresenceChecker])
  end

  it 'does not pass the selection keyword to processors when no selection is given' do
    legacy = Class.new do
      define_method(:initialize) { |_configuration| }
      define_method(:reports) { [] }
    end
    allow(DatabaseConsistency::Processors::BaseProcessor).to receive(:descendants).and_return([legacy])

    expect(DatabaseConsistency::Processors.reports(DatabaseConsistency::Configuration.new)).to eq([])
  end

  it 'builds legacy processors without the selection keyword and still filters their reports' do
    report = DatabaseConsistency::Report.new(
      checker_name: 'Other', table_or_model_name: 'T', column_or_attribute_name: 'c',
      status: :fail, error_slug: :x, error_message: nil
    )
    legacy = Class.new do
      define_method(:initialize) { |_configuration| }
      define_method(:reports) { [report] }
    end
    allow(DatabaseConsistency::Processors::BaseProcessor).to receive(:descendants).and_return([legacy])
    configuration = DatabaseConsistency::Configuration.new

    expect(DatabaseConsistency::Processors.reports(configuration, only_checkers: %w[ColumnPresenceChecker])).to eq([])
    expect(DatabaseConsistency::Processors.reports(configuration, only_checkers: %w[Other])).to eq([report])
  end

  it 'rejects unknown checker names before running anything' do
    expect(DatabaseConsistency::Processors).not_to receive(:reports)

    expect { audit(only_checkers: %w[ColumnPresenceChecker Nope]) }
      .to raise_error(DatabaseConsistency::Errors::UnknownChecker, /Nope/)
  end

  it 'rejects combining with todo generation' do
    expect(DatabaseConsistency::Writers::TodoWriter).not_to receive(:write)

    expect { audit(only_checkers: %w[ColumnPresenceChecker], todo: true) }.to raise_error(ArgumentError, /todo/)
  end

  it 'validates names after configuration has loaded custom checkers' do
    allow(DatabaseConsistency::Configuration).to receive(:new).and_wrap_original do |original, *args|
      stub_const('CustomLoadedChecker', Class.new(DatabaseConsistency::Checkers::ColumnChecker) do
        def report; end
      end)
      original.call(*args)
    end

    code, = audit(only_checkers: %w[CustomLoadedChecker], autofix: true)

    expect(code).to eq(0)
  end

  it 'rejects an empty selection instead of silently auditing nothing' do
    expect { audit(only_checkers: []) }.to raise_error(DatabaseConsistency::Errors::UnknownChecker, /no checkers/)
  end
end
