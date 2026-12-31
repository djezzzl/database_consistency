# frozen_string_literal: true

module DatabaseConsistency
  module Checkers
    # This class checks redundant database unique indexes
    class RedundantUniqueIndexChecker < IndexChecker
      Report = ReportBuilder.define(
        DatabaseConsistency::Report,
        :index_name,
        :covered_index_name,
        :table_name
      )

      private

      # We skip check when:
      #  - index is not unique
      def preconditions
        index.unique
      end

      # Table of possible statuses
      # | validation | status |
      # | ---------- | ------ |
      # | provided   | ok     |
      # | redundant  | fail   |
      #
      def check
        if covered_by_index
          report_template(:fail, error_slug: :redundant_unique_index)
        else
          report_template(:ok)
        end
      end

      def report_template(status, error_slug: nil)
        Report.new(
          status: status,
          error_slug: error_slug,
          error_message: nil,
          index_name: index.name,
          covered_index_name: covered_by_index&.name,
          table_name: model.table_name,
          **report_attributes
        )
      end

      def covered_by_index
        @covered_by_index ||=
          model.connection_pool.with_connection { |conn| conn.indexes(model.table_name) }.find do |another_index|
            next if index.name == another_index.name

            covered_by?(another_index)
          end
      end

      def covered_by?(another_index)
        another_index.unique && !invalid?(another_index) && clause_equals?(another_index) &&
          covers_nulls?(another_index) && contain_index?(another_index) && !duplicate_to_keep?(another_index)
      end

      def clause_equals?(another_index)
        another_index.where == index.where
      end

      # PostgreSQL leaves an invalid index behind when building it concurrently fails, e.g. because of repeated
      # NULL values. It doesn't guarantee uniqueness. ActiveRecord exposes it since 7.1
      def invalid?(definition)
        definition.respond_to?(:valid?) && !definition.valid?
      end

      # An index with NULLS NOT DISTINCT rejects repeated NULL values, which a regular unique index allows,
      # so only another index with NULLS NOT DISTINCT can cover it.
      def covers_nulls?(another_index)
        !nulls_not_distinct?(index) || nulls_not_distinct?(another_index)
      end

      # ActiveRecord exposes it since 7.1
      def nulls_not_distinct?(definition)
        definition.respond_to?(:nulls_not_distinct) && definition.nulls_not_distinct.present?
      end

      def contain_index?(another_index)
        another_index_columns = Helper.extract_index_columns(another_index.columns)
        (another_index_columns - index_columns).empty?
      end

      def duplicate_to_keep?(another_index)
        index.name < another_index.name &&
          nulls_not_distinct?(index) == nulls_not_distinct?(another_index) &&
          index_columns.uniq.sort == Helper.extract_index_columns(another_index.columns).uniq.sort
      end

      def index_columns
        @index_columns ||= Helper.extract_index_columns(index.columns)
      end
    end
  end
end
