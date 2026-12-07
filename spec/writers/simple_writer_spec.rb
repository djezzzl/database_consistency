# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Writers::SimpleWriter, :sqlite, :mysql, :postgresql do
  let!(:config) { DatabaseConsistency::Configuration.new }

  describe '#write' do
    subject(:write) { described_class.write([report], config: config) }

    context 'when the error slug is plural' do
      let(:report) do
        DatabaseConsistency::Checkers::ForeignKeyTypeChecker::Report.new(
          checker_name: 'ForeignKeyTypeChecker',
          table_or_model_name: 'User',
          column_or_attribute_name: 'company',
          status: :fail,
          error_slug: :inconsistent_types,
          error_message: nil,
          pk_name: 'id',
          pk_type: 'bigint',
          fk_name: 'company_id',
          fk_type: 'integer',
          table_to_change: 'users',
          type_to_set: ['bigint']
        )
      end

      it 'writes the message of the matching writer' do
        expect { write }.to output(
          'ForeignKeyTypeChecker fail User company foreign key (company_id) with type (integer) ' \
          "does not match primary key (id) with type (bigint)\n"
        ).to_stdout
      end
    end

    context 'when a missing unique index has conditions' do
      let(:report) do
        DatabaseConsistency::Checkers::MissingUniqueIndexChecker::Report.new(
          checker_name: 'MissingUniqueIndexChecker',
          table_or_model_name: 'Account',
          column_or_attribute_name: 'user_id',
          status: :fail,
          error_slug: :missing_unique_index,
          error_message: nil,
          table_name: 'accounts',
          columns: %w[user_id],
          index_where: '"is_default" = TRUE',
          index_where_error: nil
        )
      end

      it 'writes the expected WHERE clause' do
        expect { write }.to output(
          'MissingUniqueIndexChecker fail Account user_id model should have a partial unique index ' \
          "in the database (WHERE \"is_default\" = TRUE)\n"
        ).to_stdout
      end
    end
  end
end
