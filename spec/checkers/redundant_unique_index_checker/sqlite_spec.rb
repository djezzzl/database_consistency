# frozen_string_literal: true

require_relative '../sqlite_index_metadata_examples'

RSpec.describe DatabaseConsistency::Checkers::RedundantUniqueIndexChecker, :sqlite do
  subject(:checker) { described_class.new(model, index) }

  let(:model) { define_class }
  let(:index) { ActiveRecord::Base.connection.indexes(model.table_name).find { |index| index.name == 'index' } }

  context 'when unique indexes use explicit collations' do
    before do
      define_database_with_entity do |table|
        table.string :email
        table.string :collate
        table.string :name
      end
    end

    it 'reports duplicate indexes when the model uses a different table name case' do
      model.table_name = 'Entities'
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities (email)')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities (email)')

      expect(checker.report).to have_attributes(status: :fail, covered_index_name: 'earlier')
    end

    it 'reports duplicate indexes on a column named collate' do
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities ("collate")')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities ("collate")')

      expect(checker.report).to have_attributes(status: :fail, covered_index_name: 'earlier')
    end

    %w[entities Entities].each do |table|
      it "skips indexes shadowed by a temporary table named #{table}" do
        connection = ActiveRecord::Base.connection
        connection.execute('CREATE UNIQUE INDEX earlier ON entities (email)')
        connection.execute('CREATE UNIQUE INDEX "index" ON entities (email)')
        connection.execute("CREATE TEMP TABLE #{table} (email TEXT)")
        connection.execute('CREATE UNIQUE INDEX temp.earlier ON entities (email)')
        connection.execute('CREATE UNIQUE INDEX temp."index" ON entities (email COLLATE NOCASE)')

        expect(checker.report).to have_attributes(status: :ok, covered_index_name: nil)
      ensure
        connection.execute("DROP TABLE IF EXISTS temp.#{table}")
      end
    end

    it 'skips a main index whose name matches a temporary index on another table' do
      connection = ActiveRecord::Base.connection
      connection.execute('CREATE UNIQUE INDEX earlier ON entities (name)')
      connection.execute('CREATE UNIQUE INDEX "index" ON entities (email)')
      connection.execute('CREATE TEMP TABLE other (email TEXT)')
      connection.execute('CREATE UNIQUE INDEX temp.EARLIER ON other (email COLLATE NOCASE)')

      expect(checker.report).to have_attributes(status: :ok, covered_index_name: nil)
    ensure
      connection.execute('DROP TABLE IF EXISTS temp.other')
    end

    it 'reports duplicate main indexes when a temporary index has an unrelated name' do
      connection = ActiveRecord::Base.connection
      connection.execute('CREATE UNIQUE INDEX earlier ON entities (email)')
      connection.execute('CREATE UNIQUE INDEX "index" ON entities (email)')
      connection.execute('CREATE TEMP TABLE other (email TEXT)')
      connection.execute('CREATE UNIQUE INDEX temp.unrelated ON other (email COLLATE NOCASE)')

      expect(checker.report).to have_attributes(status: :fail, covered_index_name: 'earlier')
    ensure
      connection.execute('DROP TABLE IF EXISTS temp.other')
    end

    it 'keeps an explicit collation preceded by a byte order mark' do
      connection = ActiveRecord::Base.connection
      connection.execute('CREATE UNIQUE INDEX earlier ON entities (email)')
      connection.execute("CREATE UNIQUE INDEX \"index\" ON entities (email \uFEFFCOLLATE NOCASE)")

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps a collated unique index when a plain unique index comes first' do
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities ("email")')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities ("email" COLLATE NOCASE)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps a plain unique index when a collated unique index comes first' do
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities (email collate nocase)')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities (email)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps reordered unique indexes with different collations' do
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities (name, email COLLATE NOCASE)')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities (email, name)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps inherited NOCASE when the earlier unique index specifies BINARY' do
      ActiveRecord::Base.connection.execute('ALTER TABLE entities ADD COLUMN login TEXT COLLATE NOCASE')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities (login COLLATE BINARY)')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities (login)')

      expect(checker.report).to have_attributes(status: :ok)
    end

    it 'keeps unique indexes with identical explicit collations' do
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX earlier ON entities (email COLLATE NOCASE)')
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX "index" ON entities (email COLLATE NOCASE)')

      expect(checker.report).to have_attributes(status: :ok)
    end
  end

  context 'when another index is part of current as prefix' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index', unique: true
        table.index %i[first_name second_name], name: 'index', unique: true
      end
    end

    include_examples 'unknown SQLite index metadata'

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_unique_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'another_index'
        )
    end
  end

  context 'when another index has partial overlap only' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.string :email
        table.index %i[first_name email], name: 'another_index', unique: true
        table.index %i[first_name second_name], name: 'index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_slug: nil,
          error_message: nil
        )
    end
  end

  context 'when another index is part of current as suffix' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index', unique: true
        table.index %i[second_name first_name], name: 'index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_unique_index,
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
        table.index %i[first_name], name: 'another_index', unique: true, where: 'first_name IS NOT NULL'
        table.index %i[second_name first_name], name: 'index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_slug: nil,
          error_message: nil
        )
    end
  end

  context 'when current index is not unique' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[second_name first_name], name: 'another_index', unique: true
      end
    end

    specify do
      expect(checker.report).to be_nil
    end
  end

  context 'when another index is not unique' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index'
        table.index %i[second_name first_name], name: 'index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_message: nil,
          error_slug: nil
        )
    end
  end

  context 'when another unique index contains a column subset in a different order' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.string :birth_date
        table.index %i[first_name birth_date], name: 'another_index', unique: true
        table.index %i[second_name birth_date first_name], name: 'index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_unique_index,
          error_message: nil,
          covered_index_name: 'another_index'
        )
    end
  end

  context 'when another index has the same columns in a different order and a name that comes first' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name second_name], name: 'another_index', unique: true
        table.index %i[second_name first_name], name: 'index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_unique_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'another_index'
        )
    end
  end

  context 'when another index has the same columns in a different order and a name that comes later' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name second_name], name: 'index', unique: true
        table.index %i[second_name first_name], name: 'later_index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :ok,
          error_slug: nil,
          error_message: nil
        )
    end
  end

  context 'when equivalent unique indexes differ only by repeated columns' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.index %i[first_name], name: 'index', unique: true
      end
      ActiveRecord::Base.connection.execute('CREATE UNIQUE INDEX later_index ON entities (first_name, first_name)')
    end

    it 'reports only the later index as redundant' do
      indexes = ActiveRecord::Base.connection.indexes(model.table_name)
      reports = indexes.map { |definition| described_class.new(model, definition).report }

      expect(reports.select { |report| report.status == :fail }).to contain_exactly(
        have_attributes(index_name: 'later_index', covered_index_name: 'index')
      )
    end
  end

  context 'when another index is part of current and has a name that comes later' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name second_name], name: 'index', unique: true
        table.index %i[first_name], name: 'later_index', unique: true
      end
    end

    specify do
      expect(checker.report)
        .to have_attributes(
          checker_name: 'RedundantUniqueIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_unique_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'later_index'
        )
    end
  end
end
