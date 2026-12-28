# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Checkers::RedundantIndexChecker, :sqlite do
  subject(:checker) { described_class.new(model, index) }

  let(:model) { define_class }
  let(:index) { ActiveRecord::Base.connection.indexes(model.table_name).find { |index| index.name == 'index' } }

  it 'does not deduplicate arguments within an index expression' do
    definition = ActiveRecord::ConnectionAdapters::IndexDefinition
    expression = "printf('%s%s%s', first_name, second_name, second_name, third_name)"
    other_expression = "printf('%s%s%s', first_name, second_name, third_name)"
    indexes = [
      definition.new('entities', 'index', false, expression),
      definition.new('entities', 'another_index', true, other_expression)
    ]

    allow(ActiveRecord::Base.connection).to receive(:indexes).with(model.table_name).and_return(indexes)
    expect(checker.report).to have_attributes(status: :ok)
  end

  it 'does not treat unnamed expression keys from older adapters as repeated columns' do
    define_database_with_entity do |table|
      table.string :first_name
      table.string :second_name
      table.string :third_name
    end
    connection = ActiveRecord::Base.connection
    connection.execute('CREATE INDEX "index" ON entities (lower(first_name), lower(second_name))')
    connection.execute('CREATE UNIQUE INDEX another_index ON entities (lower(third_name))')
    definition = ActiveRecord::ConnectionAdapters::IndexDefinition
    indexes = [
      definition.new('entities', 'index', false, [nil, nil]),
      definition.new('entities', 'another_index', true, [nil])
    ]

    allow(connection).to receive(:indexes).with(model.table_name).and_return(indexes)
    expect(checker.report).to have_attributes(status: :ok)
  end

  it 'retains a plain index when a repeated key interrupts the covering prefix' do
    define_database_with_entity do |table|
      table.string :first_name
      table.string :second_name
      table.index %i[first_name second_name], name: 'index'
    end
    ActiveRecord::Base.connection.execute(
      'CREATE INDEX earlier_index ON entities (first_name, first_name, second_name)'
    )

    expect(checker.report).to have_attributes(status: :ok)
  end

  it 'does not collapse repeated keys with distinct collations' do
    define_database_with_entity { |table| table.string :first_name }
    connection = ActiveRecord::Base.connection
    connection.execute('CREATE UNIQUE INDEX earlier_index ON entities (first_name COLLATE NOCASE)')
    connection.execute(<<~SQL)
      CREATE INDEX later_index ON entities (first_name COLLATE NOCASE, first_name COLLATE BINARY)
    SQL

    definition = connection.indexes(model.table_name).find { |entry| entry.name == 'later_index' }
    expect(described_class.new(model, definition).report).to have_attributes(status: :ok)
  end

  context 'when another index includes current as prefix' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[first_name second_name], name: 'another_index'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'another_index'
        )
    end
  end

  context 'when another index has different where clause' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[first_name second_name], name: 'another_index', where: 'first_name IS NULL'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_message: nil,
          error_slug: nil
        )
    end
  end

  context 'when another index is bigger than current' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index'
        table.index %i[first_name second_name], name: 'index'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_message: nil,
          error_slug: nil
        )
    end
  end

  context 'when another index includes current but not as prefix' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[second_name first_name], name: 'another_index'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_message: nil,
          error_slug: nil
        )
    end
  end

  context 'when current index is unique' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index', unique: true
        table.index %i[second_name first_name], name: 'another_index'
      end
    end

    specify do
      expect(checker.report).to be_nil
    end
  end

  context 'when another index has the same columns and a name that comes first' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index :first_name, name: 'another_index'
        table.index %i[first_name], name: 'index'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'another_index'
        )
    end
  end

  context 'when another index has the same columns and a name that comes later' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index :first_name, name: 'index'
        table.index %i[first_name], name: 'later_index'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_slug: nil,
          error_message: nil
        )
    end
  end

  context 'when another index has the same columns, a name that comes later and is unique' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index :first_name, name: 'index'
        table.index %i[first_name], name: 'later_index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'later_index'
        )
    end
  end

  context 'when another index includes current as prefix and has a name that comes later' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[first_name second_name], name: 'later_index'
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'later_index'
        )
    end
  end
end
