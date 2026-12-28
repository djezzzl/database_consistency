# frozen_string_literal: true

module DatabaseConsistency
  module Checkers
    # This class checks redundant database indexes
    class RedundantIndexChecker < IndexChecker
      Report = ReportBuilder.define(
        DatabaseConsistency::Report,
        :covered_index_name,
        :table_name,
        :index_name
      )

      PLAIN_KEY_OPTIONS = %i[opclasses orders lengths include].freeze

      private

      # We skip check when:
      #  - index is unique
      def preconditions
        !index.unique && Helper.btree_index?(index)
      end

      # Table of possible statuses
      # | validation | status |
      # | ---------- | ------ |
      # | provided   | ok     |
      # | redundant  | fail   |
      #
      def check
        if covered_by_index
          report_template(:fail, error_slug: :redundant_index)
        else
          report_template(:ok)
        end
      end

      def report_template(status, error_slug: nil)
        Report.new(
          status: status,
          error_slug: error_slug,
          error_message: nil,
          covered_index_name: covered_by_index&.name,
          index_name: index.name,
          table_name: model.table_name,
          **report_attributes
        )
      end

      def covered_by_index
        @covered_by_index ||=
          model.connection_pool.with_connection { |conn| conn.indexes(model.table_name) }.find do |another_index|
            next if index.name == another_index.name || !Helper.btree_index?(another_index)

            covered_by?(another_index)
          end
      end

      def covered_by?(another_index)
        clause_equals?(another_index) && include_index_as_prefix?(index, another_index) &&
          !duplicate_to_keep?(another_index)
      end

      def clause_equals?(another_index)
        another_index.where == index.where
      end

      # Repeated columns add nothing to the key, so the covered index is compared without them.
      # The covering index keeps its real prefix: (a, a, b) does not cover (a, b).
      def include_index_as_prefix?(covered, covering)
        covered_columns = columns_of(covered)
        covering_columns = columns_of(covering)
        candidates = [covered_columns]
        candidates << covered_columns.uniq if plain_keys?(covered, covering)
        candidates.any? { |columns| columns == covering_columns.first(columns.size) }
      end

      def duplicate_to_keep?(another_index)
        !another_index.unique && index.name < another_index.name &&
          comparable_columns(index, another_index) == comparable_columns(another_index, index) &&
          include_index_as_prefix?(another_index, index)
      end

      def comparable_columns(definition, other)
        plain_keys?(definition, other) ? columns_of(definition).uniq : columns_of(definition)
      end

      def plain_keys?(*definitions)
        definitions.all? do |definition|
          definition.columns.is_a?(Array) && !definition.columns.include?(nil) && PLAIN_KEY_OPTIONS.none? do |option|
            definition.respond_to?(option) && definition.public_send(option).present?
          end
        end
      end

      def columns_of(definition)
        Helper.extract_index_columns(definition.columns)
      end
    end
  end
end
