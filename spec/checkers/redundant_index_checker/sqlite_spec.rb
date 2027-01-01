# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Checkers::RedundantIndexChecker, :sqlite do
  subject(:checker) { described_class.new(model, index) }

  let(:model) { define_class }
  let(:index) { ActiveRecord::Base.connection.indexes(model.table_name).find { |index| index.name == 'index' } }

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

  context 'when covered by a unique index that is kept over another one with the same columns' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[first_name second_name], name: 'a_unique_index', unique: true
        table.index %i[second_name first_name], name: 'b_unique_index', unique: true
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
          covered_index_name: 'a_unique_index'
        )
    end
  end

  context 'when covered only by a unique index that is redundant itself' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[second_name first_name], name: 'a_unique_index', unique: true
        table.index %i[first_name second_name], name: 'b_unique_index', unique: true
      end
    end

    it 'supports custom checkers that accept only the model and index' do
      legacy_checker = Struct.new(:model, :index) do
        def report_if_enabled?(_configuration)
          index.name
        end
      end
      processor = DatabaseConsistency::Processors::IndexesProcessor.new
      allow(processor).to receive(:enabled_checkers).and_return([legacy_checker])
      allow(DatabaseConsistency::Helper).to receive(:parent_models).and_return([model])

      expect(processor.reports(catch_errors: false)).to contain_exactly('index', 'a_unique_index', 'b_unique_index')
    end

    it 'loads the table indexes once when checking redundant indexes together' do
      allow(DatabaseConsistency::Helper).to receive(:parent_models).and_return([model])
      connection = model.connection
      allow(connection).to receive(:indexes).and_call_original

      reports = DatabaseConsistency::Processors::IndexesProcessor.new(
        only_checkers: %w[RedundantIndexChecker RedundantUniqueIndexChecker]
      ).reports(catch_errors: false)

      expect(reports).to include(have_attributes(index_name: 'index', status: :ok))
      expect(connection).to have_received(:indexes).with(model.table_name).once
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

  context 'when covered by a redundant unique index and by an index that is kept' do
    before do
      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.string :third_name
        table.index %i[first_name], name: 'index'
        table.index %i[first_name third_name], name: 'another_index'
        table.index %i[second_name], name: 'a_unique_index', unique: true
        table.index %i[first_name second_name], name: 'b_unique_index', unique: true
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

  context 'when covered by a redundant unique index that is not reported because its checker is disabled' do
    before do
      allow(DatabaseConsistency::Checkers::RedundantUniqueIndexChecker).to receive(:enabled?).and_return(false)

      define_database_with_entity do |table|
        table.string :first_name
        table.string :second_name
        table.index %i[first_name], name: 'index'
        table.index %i[second_name first_name], name: 'a_unique_index', unique: true
        table.index %i[first_name second_name], name: 'b_unique_index', unique: true
      end
    end

    specify do
      expect(checker.report_if_enabled?(DatabaseConsistency::Configuration.new))
        .to have_attributes(
          checker_name: 'RedundantIndexChecker',
          table_or_model_name: model.name,
          column_or_attribute_name: 'index',
          status: :fail,
          error_slug: :redundant_index,
          error_message: nil,
          index_name: 'index',
          covered_index_name: 'b_unique_index'
        )
    end
  end
end
