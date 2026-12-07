# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Writers::Autofix::MissingUniqueIndex, :sqlite, :mysql, :postgresql do
  let(:writer) { described_class.new(report) }
  let(:index_where_error) { nil }
  let(:report) do
    double(
      'report',
      table_name: 'entities',
      columns: %w[account_id],
      index_where: index_where,
      index_where_error: index_where_error
    )
  end

  before do
    allow(writer).to receive(:migration_path) { |name| "db/migrate/20230101000000_#{name}.rb" }
    allow(Dir).to receive(:[]).and_return([])
    allow(ActiveRecord::Migration).to receive(:current_version).and_return('7.0')
  end

  def written_migration
    migration = nil
    allow(File).to receive(:write) { |_path, content| migration = content }
    writer.fix!
    migration
  end

  context 'when the validation has no conditions' do
    let(:index_where) { nil }

    it 'writes a plain unique index' do
      expect(written_migration).to include(
        "add_index :entities, :account_id, name: :index_entities_account_id, unique: true\n"
      )
    end

    it { expect(writer.skip_reason).to be_nil }
  end

  context 'when the validation has conditions' do
    let(:index_where) { %("is_default" = TRUE AND "name" != 'a"\#{x}\\b\\\\c') }

    it 'writes a partial unique index with the conditions as a Ruby string' do
      expect(written_migration).to match(
        /add_index :entities, :account_id, name: :index_entities_account_id_\h{8}, unique: true, where: (.+)\n/
      )
      expect(eval(written_migration[/where: (.+)\n/, 1])).to eq(index_where) # rubocop:disable Security/Eval
    end

    it 'names the migration apart from a plain index on the same columns' do
      expect(writer.send(:migration_name)).to match(/\Aadd_entities_account_id_\h{8}_partial_index\z/)
    end
  end

  context 'when the conditions cannot be an index WHERE clause' do
    let(:index_where) { nil }
    let(:index_where_error) { 'the database does not support partial indexes' }

    it 'reports the skip reason' do
      expect(writer.skip_reason).to eq('the database does not support partial indexes')
    end
  end
end
