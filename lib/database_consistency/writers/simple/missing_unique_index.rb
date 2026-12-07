# frozen_string_literal: true

module DatabaseConsistency
  module Writers
    module Simple
      class MissingUniqueIndex < Base # :nodoc:
        private

        def template
          if report.index_where
            'model should have a partial unique index in the database (WHERE %<index_where>s)'
          elsif report.index_where_error
            'model should have a partial unique index in the database matching the uniqueness conditions'
          else
            'model should have a unique index in the database'
          end
        end

        def attributes
          { index_where: report.index_where }
        end

        def unique_attributes
          {
            table_name: report.table_name,
            columns: report.columns,
            unique: true,
            index_where: report.index_where,
            index_where_error: report.index_where_error
          }
        end
      end
    end
  end
end
