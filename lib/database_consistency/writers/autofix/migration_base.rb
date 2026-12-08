# frozen_string_literal: true

require 'fileutils'

module DatabaseConsistency
  module Writers
    module Autofix
      class MigrationBase < Base # :nodoc:
        include Helpers::Migration

        def fix!
          unless migratable_database?
            return puts "Skipping migration #{migration_name} because database #{database_name} does not run migrations"
          end

          file_path = migration_path(migration_name)

          if Dir[*migration_path_pattern(migration_name)].any?
            puts "Skipping migration #{migration_name} because it already exists"
          else
            FileUtils.mkdir_p(File.dirname(file_path))
            File.write(file_path, migration)
          end
        end

        def attributes
          {}
        end

        private

        def migration
          attributes.merge(migration_configuration(migration_name)).reduce(File.read(template_path)) do |str, (k, v)|
            str.gsub("%<#{k}>s", v.to_s)
          end
        end
      end
    end
  end
end
