# frozen_string_literal: true

# `encrypts` (ActiveRecord 7.0+) adds a length validator for each encrypted string column with a limit, and it
#   does so lazily: the first schema load (e.g. the first `model.columns` call) runs
#   `add_length_validation_for_encrypted_columns`. When that load happened inside an iteration over
#   `model._validators`, the new key raised "can't add a new key into hash during iteration".
RSpec.describe DatabaseConsistency::Processors, :sqlite, :mysql, :postgresql do
  if defined?(ActiveRecord::Encryption) && ActiveRecord::Encryption.config.respond_to?(:validate_column_size)
    subject(:reports) { processor.new(DatabaseConsistency::Configuration.new).reports(catch_errors: false) }

    before do
      ActiveRecord::Encryption.configure(
        primary_key: 'test primary key',
        deterministic_key: 'test deterministic key',
        key_derivation_salt: 'test key derivation salt'
      )
      allow(DatabaseConsistency::Helper).to receive(:project_klass?).and_return(true)

      define_database_with_entity do |table|
        table.string :email, null: false
        table.string :secret, limit: 255
      end
      define_class('Entity', :entities) do |klass|
        klass.validates :email, presence: true, uniqueness: true
        klass.encrypts :secret
      end

      allow(ActiveRecord::Base).to receive(:descendants).and_return([Entity])

      # A checker rescues its own errors and returns no report, so the crash shows up here.
      expect(DatabaseConsistency::RescueError).not_to receive(:call)
    end

    describe DatabaseConsistency::Processors::ValidatorsFractionsProcessor do
      let(:processor) { described_class }

      it 'checks the model whose schema has not been loaded yet' do
        expect(reports).to include(
          have_attributes(
            checker_name: 'ColumnPresenceChecker',
            table_or_model_name: 'Entity',
            column_or_attribute_name: 'email',
            status: :ok
          )
        )
      end

      it 'passes the length validators added by `encrypts` to the checkers' do
        allow(DatabaseConsistency::Checkers::ColumnPresenceChecker).to receive(:new).and_call_original

        reports

        expect(DatabaseConsistency::Checkers::ColumnPresenceChecker).to have_received(:new).with(
          Entity, :secret, [an_instance_of(ActiveRecord::Validations::LengthValidator)]
        )
      end
    end

    describe DatabaseConsistency::Processors::ValidatorsProcessor do
      let(:processor) { described_class }

      it 'passes the length validators added by `encrypts` to the checkers' do
        allow(DatabaseConsistency::Checkers::MissingUniqueIndexChecker).to receive(:new).and_call_original

        reports

        expect(DatabaseConsistency::Checkers::MissingUniqueIndexChecker).to have_received(:new).with(
          Entity, :secret, an_instance_of(ActiveRecord::Validations::LengthValidator)
        )
      end
    end
  end
end
