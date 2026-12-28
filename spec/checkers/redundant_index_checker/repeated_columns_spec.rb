# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Checkers::RedundantIndexChecker, :sqlite, :postgresql do
  let(:model) { define_class }

  before do
    define_database_with_entity do |table|
      table.string :first_name
      table.string :second_name
      table.string :third_name
    end
  end

  def skip_without_deduplication
    return if ActiveRecord::ConnectionAdapters::IndexDefinition.method_defined?(:opclasses)

    skip 'Repeated columns are deduplicated only when ActiveRecord exposes operator classes (5.2+)'
  end

  def reports_for_indexes(*statements)
    connection = ActiveRecord::Base.connection
    statements.each { |statement| connection.execute(statement) }
    connection.indexes(model.table_name).map { |index| described_class.new(model, index).report }
  end

  it 'reports the repeated non-unique index but not the covering unique index' do
    skip_without_deduplication

    reports = reports_for_indexes(
      'CREATE INDEX repeated_index ON entities (first_name, first_name)',
      'CREATE UNIQUE INDEX unique_index ON entities (first_name)'
    )

    expect(reports).to contain_exactly(
      have_attributes(status: :fail, index_name: 'repeated_index', covered_index_name: 'unique_index'),
      nil
    )
  end

  it 'keeps one of two equivalent non-unique indexes' do
    skip_without_deduplication

    reports = reports_for_indexes(
      'CREATE INDEX first_index ON entities (first_name)',
      'CREATE INDEX second_index ON entities (first_name, first_name)'
    )

    expect(reports).to contain_exactly(
      have_attributes(status: :ok, index_name: 'first_index'),
      have_attributes(status: :fail, index_name: 'second_index', covered_index_name: 'first_index')
    )
  end

  it 'keeps one of three equivalent non-unique indexes' do
    skip_without_deduplication

    reports = reports_for_indexes(
      'CREATE INDEX first_index ON entities (first_name, second_name, first_name)',
      'CREATE INDEX second_index ON entities (first_name, second_name)',
      'CREATE INDEX third_index ON entities (first_name, first_name, second_name)'
    )

    expect(reports).to contain_exactly(
      have_attributes(status: :fail, index_name: 'first_index', covered_index_name: 'second_index'),
      have_attributes(status: :ok, index_name: 'second_index'),
      have_attributes(status: :fail, index_name: 'third_index')
    )
  end

  it 'preserves the first occurrence order when comparing prefixes' do
    skip_without_deduplication

    reports = reports_for_indexes(
      'CREATE INDEX repeated_index ON entities (second_name, first_name, second_name)',
      'CREATE UNIQUE INDEX covering_index ON entities (second_name, first_name, third_name, third_name)'
    )

    expect(reports.compact).to contain_exactly(
      have_attributes(status: :fail, index_name: 'repeated_index', covered_index_name: 'covering_index')
    )
  end

  it 'does not treat a different column order as a matching prefix' do
    reports = reports_for_indexes(
      'CREATE INDEX repeated_index ON entities (second_name, first_name, second_name)',
      'CREATE UNIQUE INDEX reversed_index ON entities (first_name, second_name, third_name)'
    )

    expect(reports.compact).to contain_exactly(have_attributes(status: :ok, index_name: 'repeated_index'))
  end

  it 'keeps one index when mixed sort orders make each index cover another' do
    skip_without_deduplication

    reports = reports_for_indexes(
      'CREATE INDEX first_index ON entities (first_name)',
      'CREATE INDEX second_index ON entities (first_name, first_name)',
      'CREATE INDEX third_index ON entities (first_name DESC, first_name)'
    )

    expect(reports.count { |report| report.status == :ok }).to eq(1)
  end

  it 'reports an index that is a one-way prefix of a longer index' do
    reports = reports_for_indexes(
      'CREATE INDEX first_index ON entities (first_name, first_name, second_name)',
      'CREATE INDEX second_index ON entities (first_name, first_name, second_name, first_name)'
    )

    expect(reports).to contain_exactly(
      have_attributes(status: :fail, index_name: 'first_index', covered_index_name: 'second_index'),
      have_attributes(status: :ok, index_name: 'second_index')
    )
  end
end
