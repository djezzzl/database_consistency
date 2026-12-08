# frozen_string_literal: true

RSpec.describe DatabaseConsistency::Writers::Autofix::RedundantIndex, :sqlite, :mysql, :postgresql do
  let(:report) do
    double('report', index_name: 'index_users_on_email', table_name: 'users')
  end
  let(:writer) { described_class.new(report) }

  describe '#attributes' do
    subject(:attributes) { writer.attributes }

    it 'returns index_name and table_name from the report' do
      expect(attributes).to eq(index_name: 'index_users_on_email', table_name: 'users')
    end
  end

  describe '#fix!' do
    let(:file_path) { 'db/migrate/20230101000000_remove_index_users_on_email_index.rb' }

    before do
      allow(writer).to receive(:migration_path).with('remove_index_users_on_email_index').and_return(file_path)
      allow(writer).to receive(:migration_path_pattern).with('remove_index_users_on_email_index').and_return(
        'db/migrate/*_remove_index_users_on_email_index.rb'
      )
      allow(Dir).to receive(:[]).with('db/migrate/*_remove_index_users_on_email_index.rb').and_return([])
      allow(File).to receive(:write)
      allow(FileUtils).to receive(:mkdir_p)
      allow(ActiveRecord::Migration).to receive(:current_version).and_return('4.2')
    end

    it 'creates the migrations directory when it does not exist yet' do
      writer.fix!
      expect(FileUtils).to have_received(:mkdir_p).with('db/migrate')
    end

    it 'writes a migration that removes the index' do
      writer.fix!
      expect(File).to have_received(:write).with(
        file_path,
        include("remove_index 'users', name: 'index_users_on_email'")
      )
    end
  end

  describe '#fix! for a database that does not run migrations' do
    before do
      allow(writer).to receive(:migratable_database?).and_return(false)
      allow(writer).to receive(:database_name).and_return('animals_replica')
      allow(File).to receive(:write)
    end

    it 'skips the migration instead of writing it elsewhere' do
      expect { writer.fix! }.to output(
        /Skipping migration remove_index_users_on_email_index because database animals_replica/
      ).to_stdout
      expect(File).not_to have_received(:write)
    end
  end
end
