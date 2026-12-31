# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Checkers::RedundantUniqueIndexChecker, :postgresql do
  subject(:checker) { described_class.new(model, index) }

  let(:model) { define_class }
  let(:index) { ActiveRecord::Base.connection.indexes(model.table_name).find { |index| index.name == 'index' } }

  context 'when another index is part of current as prefix' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index', unique: true
        table.index %i[first_name second_name], name: 'index', unique: true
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
          error_slug: nil,
          error_message: nil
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

  context 'when indexes treat NULL values differently' do
    before do
      unless ActiveRecord.version >= Gem::Version.new('7.1') && ActiveRecord::Base.connection.supports_nulls_not_distinct?
        skip('Requires ActiveRecord 7.1+ and PostgreSQL 15+')
      end
    end

    let(:failed_reports) do
      indexes = ActiveRecord::Base.connection.indexes(model.table_name)
      reports = indexes.map { |definition| described_class.new(model, definition).report }
      reports.select { |report| report.status == :fail }
    end

    it 'keeps the NULLS NOT DISTINCT index when its name comes later' do
      define_database_with_entity do |table|
        table.string :first_name
        table.index %i[first_name], name: 'index', unique: true
        table.index %i[first_name], name: 'later_index', unique: true, nulls_not_distinct: true
      end

      expect(failed_reports).to contain_exactly(
        have_attributes(index_name: 'index', covered_index_name: 'later_index')
      )
    end

    it 'keeps the NULLS NOT DISTINCT index when its name comes first' do
      define_database_with_entity do |table|
        table.string :first_name
        table.index %i[first_name], name: 'index', unique: true, nulls_not_distinct: true
        table.index %i[first_name], name: 'later_index', unique: true
      end

      expect(failed_reports).to contain_exactly(
        have_attributes(index_name: 'later_index', covered_index_name: 'index')
      )
    end

    it 'does not report a NULLS NOT DISTINCT index covered only by columns' do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index', unique: true
        table.index %i[first_name second_name], name: 'index', unique: true, nulls_not_distinct: true
      end

      expect(failed_reports).to be_empty
    end

    it 'reports an index covered by a NULLS NOT DISTINCT index' do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'another_index', unique: true, nulls_not_distinct: true
        table.index %i[first_name second_name], name: 'index', unique: true
      end

      expect(failed_reports).to contain_exactly(
        have_attributes(index_name: 'index', covered_index_name: 'another_index')
      )
    end

    it 'does not report an index covered by an invalid index' do
      define_database_with_entity do |table|
        table.string :first_name
        table.index %i[first_name], name: 'index', unique: true
      end

      # Building the index concurrently fails because of the repeated NULL and leaves an invalid index
      connection = ActiveRecord::Base.connection
      connection.execute('INSERT INTO entities (first_name) VALUES (NULL), (NULL)')
      expect do
        connection.add_index(:entities, :first_name, name: 'later_index', unique: true, nulls_not_distinct: true,
                                                     algorithm: :concurrently)
      end.to raise_error(ActiveRecord::RecordNotUnique)

      expect(failed_reports).not_to include(have_attributes(index_name: 'index'))
    end

    it 'reports only the later of two equal NULLS NOT DISTINCT indexes' do
      define_database_with_entity do |table|
        table.string :first_name
        table.index %i[first_name], name: 'index', unique: true, nulls_not_distinct: true
        table.index %i[first_name], name: 'later_index', unique: true, nulls_not_distinct: true
      end

      expect(failed_reports).to contain_exactly(
        have_attributes(index_name: 'later_index', covered_index_name: 'index')
      )
    end
  end
end
