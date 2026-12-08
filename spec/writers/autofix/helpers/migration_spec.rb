# frozen_string_literal: true

require 'tmpdir'

RSpec.describe DatabaseConsistency::Writers::Autofix::Helpers::Migration, :sqlite, :mysql, :postgresql do
  let(:helper) { Class.new { include DatabaseConsistency::Writers::Autofix::Helpers::Migration }.new }

  describe '#migration_path' do
    subject(:migration_path) { helper.migration_path('add_index') }

    before do
      migrations = last_version ? [double('migration', version: last_version)] : []
      allow(helper).to receive(:migration_context).and_return(double('context', migrations: migrations))
      allow(ActiveRecord::Migration).to receive(:next_migration_number) { |number| format('%.14d', number) }
    end

    context 'when the last version is at the end of a minute' do
      let(:last_version) { 20_230_101_000_059 }

      it 'uses the start of the next minute' do
        expect(migration_path).to eq('db/migrate/20230101000100_add_index.rb')
      end
    end

    context 'when the last version is at the end of a day' do
      let(:last_version) { 20_231_231_235_959 }

      it 'uses the start of the next day' do
        expect(migration_path).to eq('db/migrate/20240101000000_add_index.rb')
      end
    end

    context 'when the last version is not a timestamp' do
      let(:last_version) { 5 }

      it 'adds one' do
        expect(migration_path).to eq('db/migrate/00000000000006_add_index.rb')
      end
    end

    context 'when there are no migrations' do
      let(:last_version) { nil }

      it 'starts at one' do
        expect(migration_path).to eq('db/migrate/00000000000001_add_index.rb')
      end
    end
  end

  describe 'database routing', skip: !defined?(ActiveRecord::MigrationContext) && 'needs MigrationContext' do
    let(:report) do
      DatabaseConsistency::Report.new(
        checker_name: 'RedundantIndexChecker', table_or_model_name: 'Animal', column_or_attribute_name: 'index',
        status: :fail, error_slug: :redundant_index, error_message: nil
      )
    end
    let(:helper) do
      Class.new do
        include DatabaseConsistency::Writers::Autofix::Helpers::Migration
        attr_reader :report

        def initialize(report)
          @report = report
        end
      end.new(report)
    end
    let(:tmpdir) { Dir.mktmpdir }
    let(:primary_dir) { File.join(tmpdir, 'db/migrate') }
    let(:animals_dir) { File.join(tmpdir, 'db/animals_migrate') }
    let(:model) { define_class('Animal', :animals) }

    def stub_database_config(model, name, hash)
      config = { adapter: 'sqlite3', database: ':memory:' }.merge(hash)
      if ActiveRecord::Base.respond_to?(:connection_db_config)
        db_config = ActiveRecord::DatabaseConfigurations::HashConfig.new('test', name, config)
        allow(model).to receive(:connection_db_config).and_return(db_config)
      else
        allow(model).to receive(:connection_config).and_return(config)
      end
    end

    def write_migration(dir, version, name)
      FileUtils.mkdir_p(dir)
      File.write(File.join(dir, "#{version}_#{name}.rb"), "class #{name.camelcase}; end\n")
    end

    before do
      allow(ActiveRecord::Migrator).to receive(:migrations_paths).and_return([primary_dir])
      allow(ActiveRecord::Migration).to receive(:next_migration_number) { |number| format('%.14d', number) }
      write_migration(primary_dir, 20_240_101_000_000, 'create_users')
      write_migration(animals_dir, 20_230_101_000_000, 'create_animals')
    end

    after { FileUtils.remove_entry(tmpdir) }

    context 'when the report has no database model' do
      it 'uses the configured primary migrations path and its versions' do
        expect(helper.migration_path('add_index')).to eq(File.join(primary_dir, '20240101000001_add_index.rb'))
        expect(helper.migration_path_pattern('add_index')).to eq([File.join(primary_dir, '*_add_index.rb')])
      end
    end

    context 'when the database model has no own migrations paths' do
      before do
        stub_database_config(model, 'animals', {})
        report.database_model = model
      end

      it 'falls back to the configured primary migrations path like Rails does' do
        expect(helper.migration_path('add_index')).to eq(File.join(primary_dir, '20240101000001_add_index.rb'))
      end
    end

    context 'when the database model has its own migrations paths' do
      before do
        stub_database_config(model, 'animals', migrations_paths: paths)
        report.database_model = model
      end

      let(:paths) { animals_dir }

      if ActiveRecord::VERSION::MAJOR >= 6
        it 'uses the database migrations path and versions' do
          expect(helper.migration_path('add_index')).to eq(File.join(animals_dir, '20230101000001_add_index.rb'))
          expect(helper.migration_path_pattern('add_index')).to eq([File.join(animals_dir, '*_add_index.rb')])
        end

        context 'with several paths' do
          let(:paths) { [animals_dir, File.join(tmpdir, 'db/animals_extra_migrate')] }

          before { write_migration(paths.last, 20_230_601_000_000, 'add_name_to_animals') }

          it 'writes to the first path and considers versions from all of them' do
            expect(helper.migration_path('add_index')).to eq(File.join(animals_dir, '20230601000001_add_index.rb'))
          end

          it 'finds existing migrations in any of them' do
            expect(Dir[*helper.migration_path_pattern('add_name_to_animals')]).to contain_exactly(
              File.join(paths.last, '20230601000000_add_name_to_animals.rb')
            )
          end
        end
      end

      if ActiveRecord::ConnectionAdapters::ConnectionPool.method_defined?(:internal_metadata)
        context 'when the database model has its own connection' do
          before { model.establish_connection(adapter: 'sqlite3', database: ':memory:') }

          after { model.remove_connection }

          it 'builds the migration context on that connection pool' do
            context = helper.migration_context
            expect(context.schema_migration.instance_variable_get(:@pool)).to equal(model.connection_pool)
            expect(context.internal_metadata.instance_variable_get(:@pool)).to equal(model.connection_pool)
          end
        end
      end

      context 'when Active Record does not support per-database migrations paths' do
        before { stub_const('ActiveRecord::VERSION::MAJOR', 5) }

        it 'keeps the legacy global migrations path' do
          expect(helper.migration_path('add_index')).to eq(File.join(primary_dir, '20240101000001_add_index.rb'))
        end
      end
    end

    if ActiveRecord::VERSION::MAJOR >= 6
      describe '#migratable_database?' do
        before { report.database_model = model }

        it 'is true for a writable database' do
          stub_database_config(model, 'animals', migrations_paths: animals_dir)
          expect(helper.migratable_database?).to be(true)
        end

        it 'is false for a replica' do
          stub_database_config(model, 'animals_replica', replica: true)
          expect(helper.migratable_database?).to be(false)
        end

        it 'ignores replica configuration when Active Record does not support it' do
          stub_database_config(model, 'animals_replica', replica: true)
          stub_const('ActiveRecord::VERSION::MAJOR', 5)
          expect(helper.migratable_database?).to be(true)
        end

        if ActiveRecord::VERSION::MAJOR >= 7
          it 'is false for a database without database tasks' do
            stub_database_config(model, 'animals', database_tasks: false)
            expect(helper.migratable_database?).to be(false)
          end
        end
      end
    end
  end
end
