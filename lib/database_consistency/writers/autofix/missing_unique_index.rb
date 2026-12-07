# frozen_string_literal: true

require 'digest'

module DatabaseConsistency
  module Writers
    module Autofix
      class MissingUniqueIndex < HasOneMissingUniqueIndex # :nodoc:
        def attributes
          super.merge(where: where_option, review_note: review_note)
        end

        OPT_IN_REASON =
          'partial unique indexes are generated only on request, since the uniqueness conditions are ' \
          'rendered to SQL once; check they do not depend on time or runtime state, then pass ' \
          '--autofix-partial-indexes or set `autofix_partial_indexes: true` under DatabaseConsistencySettings'

        def skip_reason
          return report.index_where_error if report.index_where_error
          return OPT_IN_REASON if report.index_where && !config&.autofix_partial_indexes?

          nil
        end

        private

        def template_path
          File.join(__dir__, 'templates', 'missing_unique_index.tt')
        end

        def migration_name
          return super unless report.index_where

          "add_#{report.table_name}_#{columns_key}_#{where_digest}_partial_index"
        end

        def index_name
          return super unless report.index_where

          "#{super.first(54)}_#{where_digest}"
        end

        def where_option
          report.index_where ? ", where: #{report.index_where.inspect}" : ''
        end

        def review_note
          return '' unless report.index_where

          "    # The WHERE clause was rendered from the uniqueness conditions when this migration was generated.\n" \
            "    # Check that the conditions do not depend on time, the current request, or other runtime state.\n"
        end

        def where_digest
          Digest::SHA256.hexdigest([report.table_name, *report.columns, report.index_where].join("\0")).first(8)
        end
      end
    end
  end
end
