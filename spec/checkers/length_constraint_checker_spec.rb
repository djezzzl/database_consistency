# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Checkers::LengthConstraintChecker, :sqlite, :mysql, :postgresql do
  subject(:checker) { described_class.new(model, column) }

  let(:model) { klass }
  let(:column) { klass.columns.first }

  before do
    define_database_with_entity { |table| table.string :email, limit: 256 }
  end

  context 'when validation is present' do
    let(:klass) { define_class { |klass| klass.validates :email, length: { maximum: 256 } } }

    specify do
      expect(checker.report).to have_attributes(
        checker_name: 'LengthConstraintChecker',
        table_or_model_name: klass.name,
        column_or_attribute_name: 'email',
        status: :ok,
        error_slug: nil,
        error_message: nil
      )
    end
  end

  context 'when validation is proc' do
    before do
      skip('AR 4 doesnt support Proc') if ActiveRecord::VERSION::MAJOR < 5
    end

    let(:klass) { define_class { |klass| klass.validates :email, length: { maximum: proc { |_| 256 } } } }

    specify do
      expect(checker.report).to have_attributes(
        checker_name: 'LengthConstraintChecker',
        table_or_model_name: klass.name,
        column_or_attribute_name: 'email',
        status: :ok,
        error_slug: nil,
        error_message: nil
      )
    end
  end

  context 'when validation is missing' do
    let(:klass) { define_class }

    specify do
      expect(checker.report).to have_attributes(
        checker_name: 'LengthConstraintChecker',
        table_or_model_name: klass.name,
        column_or_attribute_name: 'email',
        status: :fail,
        error_slug: :length_validator_missing,
        error_message: nil
      )
    end
  end

  context 'when validator length limit is smaller than limit in the database' do
    let(:klass) { define_class { |klass| klass.validates :email, length: { maximum: 100 } } }

    specify do
      expect(checker.report).to have_attributes(
        checker_name: 'LengthConstraintChecker',
        table_or_model_name: klass.name,
        column_or_attribute_name: 'email',
        status: :warning,
        error_slug: :length_validator_greater_limit,
        error_message: nil
      )
    end
  end

  context 'when validator length limit is greater than limit in the database' do
    let(:klass) { define_class { |klass| klass.validates :email, length: { maximum: 300 } } }

    specify do
      expect(checker.report).to have_attributes(
        checker_name: 'LengthConstraintChecker',
        table_or_model_name: klass.name,
        column_or_attribute_name: 'email',
        status: :fail,
        error_slug: :length_validator_lower_limit,
        error_message: nil
      )
    end
  end

  context 'when validations are split' do
    [
      [{ minimum: 5 }, { maximum: 256 }],
      [{ maximum: 256 }, { minimum: 5 }],
      [{ minimum: 5 }, { is: 256 }],
      [{ is: 256 }, { minimum: 5 }]
    ].each do |first, second|
      context "with #{first} before #{second}" do
        let(:klass) do
          define_class do |klass|
            klass.validates :email, length: first
            klass.validates :email, length: second
          end
        end

        specify do
          expect(checker.report).to have_attributes(
            checker_name: 'LengthConstraintChecker',
            table_or_model_name: klass.name,
            column_or_attribute_name: 'email',
            status: :ok,
            error_slug: nil,
            error_message: nil
          )
        end
      end
    end
  end

  context 'when there are several validations with an upper bound' do
    let(:klass) do
      define_class do |klass|
        klass.validates :email, length: { maximum: 100 }
        klass.validates :email, length: { maximum: 256 }
      end
    end

    it 'uses the first one' do
      expect(checker.report).to have_attributes(status: :warning, error_slug: :length_validator_greater_limit)
    end
  end

  context 'when validation has only a lower bound' do
    let(:klass) { define_class { |klass| klass.validates :email, length: { minimum: 5 } } }

    specify do
      expect(checker.report).to have_attributes(
        checker_name: 'LengthConstraintChecker',
        table_or_model_name: klass.name,
        column_or_attribute_name: 'email',
        status: :fail,
        error_slug: :length_validator_lower_limit,
        error_message: nil
      )
    end
  end
end
