# frozen_string_literal: true

require_relative '../sqlite_index_metadata_examples'

RSpec.describe DatabaseConsistency::Checkers::RedundantIndexChecker, :sqlite do
  subject(:checker) { described_class.new(model, index) }

  let(:model) { define_class }
  let(:index) { ActiveRecord::Base.connection.indexes(model.table_name).find { |index| index.name == 'index' } }

  context 'when indexes use explicit collations' do
    before do
      define_database_with_entity do |table|
        table.string :email
        table.string :collate
        table.string :name
      end
    end

    it 'reports duplicate indexes when the model uses a different table name case' do
      model.table_name = 'Entities'
      ActiveRecord::Base.connection.execute('CREATE INDEX earlier ON entities (email)')
      ActiveRecord::Base.connection.execute('CREATE INDEX "index" ON entities (email)')

      expect(checker.report).to have_attributes(status: :fail, covered_index_name: 'earlier')
    end

    it 'reports duplicate indexes on a column named collate' do
      ActiveRecord::Base.connection.execute('CREATE INDEX earlier ON entities ("collate")')
      ActiveRecord::Base.connection.execute('CREATE INDEX "index" ON entities ("collate")')

      expect(checker.report).to have_attributes(status: :fail, covered_index_name: 'earlier')
    end

    it 'keeps a collated index when a plain index comes first' do
      ActiveRecord::Base.connection.execute('CREATE INDEX earlier ON entities ("email")')
      ActiveRecord::Base.connection.execute('CREATE INDEX "index" ON entities ("email" COLLATE NOCASE)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps a plain index when a collated index comes first' do
      ActiveRecord::Base.connection.execute('CREATE INDEX earlier ON entities (email collate nocase)')
      ActiveRecord::Base.connection.execute('CREATE INDEX "index" ON entities (email)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps a plain index when a collated unique index comes later' do
      ActiveRecord::Base.connection.execute('CREATE INDEX "index" ON entities (email)')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX later ON entities (email COLLATE NOCASE)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps a plain index matching a collated prefix' do
      ActiveRecord::Base.connection.execute('CREATE INDEX "index" ON entities (email)')
      ActiveRecord::Base.connection.execute('CREATE INDEX later ON entities (email COLLATE NOCASE, name)')

      expect(checker.report).to have_attributes(status: :ok)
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

    include_examples 'unknown SQLite index metadata'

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
