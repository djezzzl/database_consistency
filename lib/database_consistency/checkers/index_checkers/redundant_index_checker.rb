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
        @covered_by_index ||= model.connection_pool.with_connection do |connection|
          connection.indexes(model.table_name).find do |another_index|
            next if index.name == another_index.name || !Helper.btree_index?(another_index)

            covered_by?(another_index, connection)
          end
        end
      end

      def covered_by?(another_index, connection)
        return false unless clause_equals?(another_index)
        if sqlite_repeated_columns?(another_index, connection)
          return covered_by_sqlite_index?(another_index, connection)
        end

        columns = @index_columns ||= comparison_columns(index, connection)
        other_columns = comparison_columns(another_index, connection)
        prefix?(columns, other_columns) && !duplicate_to_keep?(another_index, columns, other_columns)
      end

      def clause_equals?(another_index)
        another_index.where == index.where
      end

      def prefix?(columns, covering_columns)
        columns == covering_columns.first(columns.size)
      end

      def duplicate_to_keep?(another_index, columns, other_columns)
        !another_index.unique && index.name < another_index.name && columns == other_columns
      end

      def sqlite_repeated_columns?(another_index, connection)
        return false unless connection.adapter_name == 'SQLite'

        columns = [index.columns, another_index.columns]
        columns.all?(Array) && columns.any? { |keys| keys.uniq.size < keys.size }
      end

      def covered_by_sqlite_index?(another_index, connection)
        keys = @sqlite_keys ||= sqlite_index_keys(index, connection)
        other_keys = sqlite_index_keys(another_index, connection)
        return false unless keys && other_keys && sqlite_prefix?(keys, other_keys)

        !sqlite_duplicate_to_keep?(another_index, keys, other_keys)
      end

      def sqlite_duplicate_to_keep?(another_index, keys, other_keys)
        !another_index.unique && index.name < another_index.name &&
          keys.uniq == other_keys.uniq && sqlite_prefix?(other_keys, keys)
      end

      def sqlite_prefix?(keys, covering_keys)
        # SQLite's query planner uses the covering index's actual key order.
        prefix?(keys, covering_keys) || prefix?(keys.uniq, covering_keys)
      end

      def sqlite_index_keys(definition, connection)
        rows = connection.select_all("PRAGMA index_xinfo(#{connection.quote(definition.name)})")
        keys = rows.select { |row| row['key'] == 1 }.map { |row| row.values_at('name', 'coll', 'desc') }
        keys if keys.map(&:first) == definition.columns
      end

      def comparison_columns(definition, connection)
        columns = definition.columns
        return columns.uniq if columns.is_a?(Array) && connection.adapter_name != 'SQLite'

        Helper.extract_index_columns(columns)
      end
    end
  end
end
