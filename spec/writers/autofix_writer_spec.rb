# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Writers::AutofixWriter, :sqlite, :mysql, :postgresql do
  let(:config) { DatabaseConsistency::Configuration.new }

  def build_report(status:, error_slug:, checker_name: 'NullConstraintChecker')
    double('report', status: status, error_slug: error_slug, checker_name: checker_name)
  end

  describe '#write' do
    subject(:write) { described_class.write(reports, config: config) }

    context 'when there are no reports' do
      let(:reports) { [] }

      it 'does nothing' do
        expect { write }.not_to raise_error
      end
    end

    context 'when report status is ok' do
      let(:reports) { [build_report(status: :ok, error_slug: :null_constraint_missing)] }

      it 'does not call fix!' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing).not_to receive(:fix!)
        write
      end
    end

    context 'when report status is fail' do
      let(:report) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:reports) { [report] }

      before do
        allow(report).to receive(:table_name).and_return('users')
        allow(report).to receive(:column_name).and_return('email')
      end

      it 'calls fix! on the generator' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing).to receive(:fix!)
        write
      end
    end

    context 'when error_slug has no generator' do
      let(:reports) do
        [
          build_report(status: :fail, error_slug: :unknown_slug),
          build_report(status: :fail, error_slug: :unknown_slug)
        ]
      end

      it 'reports the offenses it skipped' do
        expect { write }.to output(
          a_string_including("Skipping 2 NullConstraintChecker offense(s) (unknown_slug): no autofix is available\n")
        ).to_stdout
      end
    end

    context 'when uniqueness reports share columns but only one can be fixed' do
      def unique_report(index_where_error)
        double(
          'report', status: :fail, error_slug: :missing_unique_index, checker_name: 'MissingUniqueIndexChecker',
                    table_or_model_name: 'Entity', column_or_attribute_name: 'account_id', table_name: 'entities',
                    columns: %w[account_id], index_where: nil, index_where_error: index_where_error
        )
      end

      let(:reports) { [unique_report('the database does not support partial indexes'), unique_report(nil)] }

      it 'fixes the plain one and reports the skipped one' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::MissingUniqueIndex).to receive(:fix!).once
        expect { write }.to output(
          a_string_including(
            'Skipping autofix for MissingUniqueIndexChecker Entity account_id: ' \
            "the database does not support partial indexes\n"
          )
        ).to_stdout
      end
    end

    context 'when a uniqueness report needs a partial index' do
      let(:reports) do
        [
          double(
            'report', status: :fail, error_slug: :missing_unique_index, checker_name: 'MissingUniqueIndexChecker',
                      table_or_model_name: 'Entity', column_or_attribute_name: 'account_id', table_name: 'entities',
                      columns: %w[account_id], index_where: '"is_default" = TRUE', index_where_error: nil
          )
        ]
      end

      it 'skips it and names the opt-in' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::MissingUniqueIndex).not_to receive(:fix!)
        expect { write }.to output(
          a_string_including(
            'Skipping autofix for MissingUniqueIndexChecker Entity account_id: ', '--autofix-partial-indexes'
          )
        ).to_stdout
      end

      context 'with the opt-in' do
        before { config.autofix_partial_indexes = true }

        it 'fixes it' do
          expect_any_instance_of(DatabaseConsistency::Writers::Autofix::MissingUniqueIndex).to receive(:fix!)
          write
        end
      end
    end

    context 'when there are duplicate generators' do
      let(:report1) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:report2) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:reports) { [report1, report2] }

      before do
        [report1, report2].each do |r|
          allow(r).to receive(:table_name).and_return('users')
          allow(r).to receive(:column_name).and_return('email')
        end
      end

      it 'calls fix! only once for duplicates' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:fix!).once
        write
      end
    end

    context 'when duplicate generators target different migration directories' do
      let(:report1) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:report2) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:reports) { [report1, report2] }

      before do
        [report1, report2].each do |r|
          allow(r).to receive(:table_name).and_return('users')
          allow(r).to receive(:column_name).and_return('email')
        end
        allow_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:migrations_directory) do |generator|
            generator.report.equal?(report1) ? 'db/migrate' : 'db/animals_migrate'
          end
      end

      it 'calls fix! for each database' do
        fixed = []
        allow_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:fix!) { |generator| fixed << generator.migrations_directory }
        write
        expect(fixed).to contain_exactly('db/migrate', 'db/animals_migrate')
      end
    end

    context 'when a duplicate generator targets a database that does not run migrations' do
      let(:replica_report) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:writer_report) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:reports) { [replica_report, writer_report] }

      before do
        [replica_report, writer_report].each do |r|
          allow(r).to receive(:table_name).and_return('users')
          allow(r).to receive(:column_name).and_return('email')
        end
        allow_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:migratable_database?) { |generator| !generator.report.equal?(replica_report) }
      end

      it 'still fixes the database that runs migrations' do
        fixed = []
        allow_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:fix!) { |generator| fixed << generator.report }
        write
        expect(fixed).to contain_exactly(replica_report, writer_report)
      end
    end

    context 'when there are different generators' do
      let(:null_report) { build_report(status: :fail, error_slug: :null_constraint_missing) }
      let(:index_report) do
        build_report(status: :fail, error_slug: :redundant_index, checker_name: 'RedundantIndexChecker')
      end
      let(:reports) { [null_report, index_report] }

      before do
        allow(null_report).to receive(:table_name).and_return('users')
        allow(null_report).to receive(:column_name).and_return('email')
        allow(index_report).to receive(:index_name).and_return('index_users_on_email')
        allow(index_report).to receive(:table_name).and_return('users')
      end

      it 'calls fix! on each unique generator' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:fix!).once
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::RedundantIndex)
          .to receive(:fix!).once
        write
      end
    end

    context 'when opts restricts to a single checker name' do
      subject(:write) { described_class.write(reports, config: config, opts: ['NullConstraintChecker']) }

      let(:null_report) do
        build_report(status: :fail, error_slug: :null_constraint_missing, checker_name: 'NullConstraintChecker')
      end
      let(:index_report) do
        build_report(status: :fail, error_slug: :redundant_index, checker_name: 'RedundantIndexChecker')
      end
      let(:reports) { [null_report, index_report] }

      before do
        allow(null_report).to receive(:table_name).and_return('users')
        allow(null_report).to receive(:column_name).and_return('email')
        allow(index_report).to receive(:index_name).and_return('index_users_on_email')
        allow(index_report).to receive(:table_name).and_return('users')
      end

      it 'calls fix! only on the scoped checker generator' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:fix!).once
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::RedundantIndex)
          .not_to receive(:fix!)
        write
      end
    end

    context 'when opts lists several known checker names' do
      subject(:write) do
        described_class.write(reports, config: config, opts: %w[NullConstraintChecker RedundantIndexChecker])
      end

      let(:null_report) do
        build_report(status: :fail, error_slug: :null_constraint_missing, checker_name: 'NullConstraintChecker')
      end
      let(:index_report) do
        build_report(status: :fail, error_slug: :redundant_index, checker_name: 'RedundantIndexChecker')
      end
      let(:reports) { [null_report, index_report] }

      before do
        allow(null_report).to receive(:table_name).and_return('users')
        allow(null_report).to receive(:column_name).and_return('email')
        allow(index_report).to receive(:index_name).and_return('index_users_on_email')
        allow(index_report).to receive(:table_name).and_return('users')
      end

      it 'calls fix! on each scoped generator' do
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
          .to receive(:fix!).once
        expect_any_instance_of(DatabaseConsistency::Writers::Autofix::RedundantIndex)
          .to receive(:fix!).once
        write
      end
    end
  end

  describe '.validate_scope!' do
    subject(:validate) { described_class.validate_scope!(scope) }

    context 'when scope is nil' do
      let(:scope) { nil }

      it { expect { validate }.not_to raise_error }
    end

    context 'when scope is empty' do
      let(:scope) { [] }

      it { expect { validate }.not_to raise_error }
    end

    context 'when every name is a concrete checker' do
      let(:scope) { %w[NullConstraintChecker RedundantIndexChecker ColumnPresenceChecker] }

      it { expect { validate }.not_to raise_error }
    end

    context 'when a name is unknown' do
      let(:scope) { ['DoesNotExist'] }

      it 'raises UnknownCheckerError listing the unknown name' do
        expect { validate }.to raise_error(
          DatabaseConsistency::Writers::AutofixWriter::UnknownCheckerError,
          /DoesNotExist/
        )
      end
    end

    context 'when scope mixes known and unknown names' do
      let(:scope) { %w[NullConstraintChecker DoesNotExist] }

      it 'raises UnknownCheckerError regardless of the known ones' do
        expect { validate }.to raise_error(
          DatabaseConsistency::Writers::AutofixWriter::UnknownCheckerError,
          /DoesNotExist/
        )
      end
    end

    context 'when scope references an abstract parent class' do
      let(:scope) { ['ColumnChecker'] }

      it 'rejects abstract parents' do
        expect { validate }.to raise_error(
          DatabaseConsistency::Writers::AutofixWriter::UnknownCheckerError,
          /ColumnChecker/
        )
      end
    end
  end

  describe 'SLUG_TO_GENERATOR' do
    subject(:slug_map) { described_class::SLUG_TO_GENERATOR }

    it 'maps association_missing_index to AssociationMissingIndex' do
      expect(slug_map[:association_missing_index]).to eq(DatabaseConsistency::Writers::Autofix::AssociationMissingIndex)
    end

    it 'maps association_missing_null_constraint to NullConstraintMissing' do
      expect(slug_map[:association_missing_null_constraint])
        .to eq(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
    end

    it 'maps has_one_missing_unique_index to HasOneMissingUniqueIndex' do
      expect(slug_map[:has_one_missing_unique_index])
        .to eq(DatabaseConsistency::Writers::Autofix::HasOneMissingUniqueIndex)
    end

    it 'maps inconsistent_types to InconsistentTypes' do
      expect(slug_map[:inconsistent_types]).to eq(DatabaseConsistency::Writers::Autofix::InconsistentTypes)
    end

    it 'maps missing_foreign_key to MissingForeignKey' do
      expect(slug_map[:missing_foreign_key]).to eq(DatabaseConsistency::Writers::Autofix::MissingForeignKey)
    end

    it 'maps missing_unique_index to MissingUniqueIndex' do
      expect(slug_map[:missing_unique_index]).to eq(DatabaseConsistency::Writers::Autofix::MissingUniqueIndex)
    end

    it 'maps null_constraint_missing to NullConstraintMissing' do
      expect(slug_map[:null_constraint_missing]).to eq(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
    end

    it 'maps redundant_index to RedundantIndex' do
      expect(slug_map[:redundant_index]).to eq(DatabaseConsistency::Writers::Autofix::RedundantIndex)
    end

    it 'maps redundant_unique_index to RedundantIndex' do
      expect(slug_map[:redundant_unique_index]).to eq(DatabaseConsistency::Writers::Autofix::RedundantIndex)
    end

    it 'maps small_primary_key to InconsistentTypes' do
      expect(slug_map[:small_primary_key]).to eq(DatabaseConsistency::Writers::Autofix::InconsistentTypes)
    end

    it 'maps three_state_boolean to NullConstraintMissing' do
      expect(slug_map[:three_state_boolean]).to eq(DatabaseConsistency::Writers::Autofix::NullConstraintMissing)
    end
  end
end
