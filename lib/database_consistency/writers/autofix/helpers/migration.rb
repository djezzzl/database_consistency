# frozen_string_literal: true

require 'time'

module DatabaseConsistency
  module Writers
    module Autofix
      module Helpers
        module Migration # :nodoc:
          def migration_path(name)
            last = migration_context.migrations.last
            version = ActiveRecord::Migration.next_migration_number(next_version_number(last&.version.to_i))

            File.join(migrations_directory, "#{version}_#{name.underscore}.rb")
          end

          # Adds one second to a timestamp version, so a batch of migrations keeps valid times.
          def next_version_number(last_version)
            return last_version + 1 unless last_version.to_s.match?(/\A\d{14}\z/)

            time = Time.strptime("#{last_version} +0000", '%Y%m%d%H%M%S %z').utc
            (time + 1).strftime('%Y%m%d%H%M%S').to_i
          rescue ArgumentError
            last_version + 1
          end

          def migration_path_pattern(name)
            File.join(migrations_directory, "*_#{name.underscore}.rb")
          end

          def migration_configuration(name)
            {
              migration_name: name.camelcase,
              migration_version: ActiveRecord::Migration.current_version
            }
          end

          # Like `rails generate migration --database`, new files go to the first configured path.
          def migrations_directory
            migrations_paths.first || 'db/migrate'
          end

          def migrations_paths
            @migrations_paths ||= Array(database_migrations_paths || ActiveRecord::Migrator.migrations_paths)
          end

          # Databases that Rails never migrates must not receive migrations in another database's directory.
          def migratable_database?
            return true unless database_model && ActiveRecord::VERSION::MAJOR >= 6

            db_config = database_config
            return db_config.database_tasks? if db_config.respond_to?(:database_tasks?)
            return !db_config.replica? if db_config.respond_to?(:replica?)

            config = Helper.connection_config(database_model)
            !(config[:replica] || config['replica'])
          end

          def database_name
            Helper.database_name(database_model) if database_model
          end

          def migration_context
            if ActiveRecord::MigrationContext.instance_method(:initialize).arity == 1
              return ActiveRecord::MigrationContext.new(migrations_paths)
            end

            pool = migration_connection_owner.connection_pool
            if pool.with_connection { |conn| conn.respond_to?(:schema_migration) }
              return ActiveRecord::MigrationContext.new(migrations_paths, pool.with_connection(&:schema_migration))
            end

            ActiveRecord::MigrationContext.new(migrations_paths)
          end

          private

          def database_model
            report.database_model if respond_to?(:report) && report.respond_to?(:database_model)
          end

          def migration_connection_owner
            database_model || ActiveRecord::Base
          end

          # Per-database `migrations_paths` are honored by Rails 6.0+ only.
          def database_migrations_paths
            return unless database_model && ActiveRecord::VERSION::MAJOR >= 6

            config = Helper.connection_config(database_model)
            paths = config[:migrations_paths] || config['migrations_paths']
            paths unless Array(paths).empty?
          end

          def database_config
            database_model.connection_db_config if database_model.respond_to?(:connection_db_config)
          end
        end
      end
    end
  end
end
