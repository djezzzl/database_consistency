# frozen_string_literal: true

module DatabaseConsistency
  module Writers
    module Autofix
      class MigrationBase < Base # :nodoc:
        include Helpers::Migration

        def fix!
          file_path = migration_path(migration_name)

          if Dir[migration_path_pattern(migration_name)].any?
            puts "Skipping migration #{migration_name} because it already exists"
          else
            File.write(file_path, migration)
          end
        end

        def attributes
          {}
        end

        private

        def migration
          Helper.fill_template(File.read(template_path), attributes.merge(migration_configuration(migration_name)))
        end
      end
    end
  end
end
