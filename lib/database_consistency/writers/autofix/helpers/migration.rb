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

          # Rails rejects equal migration names in any of the database's migrations paths.
          def migration_path_pattern(name)
            migrations_paths.map { |path| File.join(path, "*_#{name.underscore}.rb") }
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
            initialize = ActiveRecord::MigrationContext.instance_method(:initialize)
            return ActiveRecord::MigrationContext.new(migrations_paths) if initialize.arity == 1

            ActiveRecord::MigrationContext.new(
              migrations_paths, *migration_context_objects.first(initialize.parameters.size - 1)
            )
          end

          private

          def database_model
            report.database_model if respond_to?(:report) && report.respond_to?(:database_model)
          end

          def migration_connection_owner
            database_model || ActiveRecord::Base
          end

          # Without them, MigrationContext defaults to the primary database's pool or connection.
          def migration_context_objects
            pool = migration_connection_owner.connection_pool
            return [pool.schema_migration, pool.internal_metadata] if pool.respond_to?(:internal_metadata)

            pool.with_connection do |conn|
              %i[schema_migration internal_metadata].select { |name| conn.respond_to?(name) }
                                                    .map { |name| conn.public_send(name) }
            end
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
