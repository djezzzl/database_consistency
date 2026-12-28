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
        return false unless clause_equals?(another_index)

        another_index_columns = comparison_columns(another_index)
        include_index_as_prefix?(another_index_columns) && !duplicate_to_keep?(another_index, another_index_columns)
      end

      def clause_equals?(another_index)
        another_index.where == index.where
      end

      def include_index_as_prefix?(another_index_columns)
        index_columns == another_index_columns.first(index_columns.size)
      end

      def duplicate_to_keep?(another_index, another_index_columns)
        !another_index.unique && index.name < another_index.name && index_columns == another_index_columns
      end

      def index_columns
        @index_columns ||= comparison_columns(index)
      end

      def comparison_columns(definition)
        columns = definition.columns
        # A SQL expression string can contain commas within a single index key.
        columns.is_a?(Array) ? columns.uniq : Helper.extract_index_columns(columns)
      end
    end
  end
end
