# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Checkers::RedundantIndexChecker, :postgresql do
  subject(:checker) { described_class.new(model, index) }

  let(:model) { define_class }
  let(:index) { ActiveRecord::Base.connection.indexes(model.table_name).find { |index| index.name == 'index' } }

  it 'retains a plain index when a repeated key interrupts the covering prefix' do
    define_database_with_entity do |table|
      table.string :first_name
      table.string :second_name
      table.index %i[first_name second_name], name: 'index'
    end
    ActiveRecord::Base.connection.execute(
      'CREATE UNIQUE INDEX covering_index ON entities (first_name, first_name, second_name)'
    )

    expect(checker.report).to have_attributes(status: :ok)
  end

  it 'does not collapse repeated keys with distinct collations' do
    define_database_with_entity { |table| table.string :first_name }
    connection = ActiveRecord::Base.connection
    connection.execute('CREATE UNIQUE INDEX earlier_index ON entities (first_name COLLATE "C")')
    connection.execute(<<~SQL)
      CREATE INDEX later_index ON entities (first_name COLLATE "C", first_name COLLATE "POSIX")
    SQL

    definition = connection.indexes(model.table_name).find { |entry| entry.name == 'later_index' }
    expect(described_class.new(model, definition).report).to have_attributes(status: :ok)
  end

  it 'does not collapse repeated keys with distinct operator classes' do
    define_database_with_entity do |table|
      table.text :first_name
      table.index :first_name, name: 'earlier_index', unique: true
    end
    connection = ActiveRecord::Base.connection
    connection.execute('CREATE INDEX later_index ON entities (first_name text_pattern_ops, first_name)')

    definition = connection.indexes(model.table_name).find { |entry| entry.name == 'later_index' }
    expect(described_class.new(model, definition).report).to have_attributes(status: :ok)
  end

  it 'retains a repeated-key index with an included column' do
    connection = ActiveRecord::Base.connection
    skip 'PostgreSQL 11+ supports included columns' if connection.select_value('SHOW server_version_num').to_i < 110_000

    define_database_with_entity do |table|
      table.string :first_name
      table.string :second_name
      table.index :first_name, name: 'earlier_index', unique: true
    end
    connection.execute('CREATE INDEX later_index ON entities (first_name, first_name) INCLUDE (second_name)')

    definition = connection.indexes(model.table_name).find { |entry| entry.name == 'later_index' }
    expect(described_class.new(model, definition).report).to have_attributes(status: :ok)
  end

  context "when index isn't btree type" do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index', using: :hash
        table.index %i[first_name second_name], name: 'another_index', using: :btree
      end
    end

    specify do
      expect(checker.report).to be_nil
    end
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
          error_message: nil,
          error_slug: :redundant_index,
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
