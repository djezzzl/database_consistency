# frozen_string_literal: true

require 'digest'

module DatabaseConsistency
  module Writers
    module Autofix
      class MissingUniqueIndex < HasOneMissingUniqueIndex # :nodoc:
        def attributes
          super.merge(where: where_option, review_note: review_note)
        end

        def skip_reason
          report.index_where_error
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
          return '' unless report.index_where && report.index_where_review

          "    # Double-check these conditions: they were rendered from the uniqueness validation when this\n" \
            "    # migration was generated, so they must not depend on time, the current request or runtime state.\n"
        end

        def where_digest
          Digest::SHA256.hexdigest([report.table_name, *report.columns, report.index_where].join("\0")).first(8)
        end
      end
    end
  end
end
