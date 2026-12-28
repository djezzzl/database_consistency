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

      IndexKeys = Struct.new(:raw, :normalized) do
        def covers?(other)
          # A repeated key in the covering index can interrupt an otherwise usable prefix.
          prefix?(other.raw) || prefix?(other.normalized)
        end

        private

        def prefix?(columns)
          columns == raw.first(columns.size)
        end
      end
      private_constant :IndexKeys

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

        keys, other_keys = comparison_keys(another_index, connection)
        keys && other_keys&.covers?(keys) && !duplicate_to_keep?(another_index, keys, other_keys)
      end

      def clause_equals?(another_index)
        another_index.where == index.where
      end

      def duplicate_to_keep?(another_index, keys, other_keys)
        !another_index.unique && index.name < another_index.name &&
          keys.normalized == other_keys.normalized && keys.covers?(other_keys)
      end

      def comparison_keys(another_index, connection)
        if repeated_columns?(another_index)
          [@index_keys ||= normalized_keys(index, connection), normalized_keys(another_index, connection)]
        else
          [@raw_index_keys ||= raw_keys(index), raw_keys(another_index)]
        end
      end

      def repeated_columns?(another_index)
        columns = [index.columns, another_index.columns]
        columns.all?(Array) && columns.any? { |keys| keys.uniq.size < keys.size }
      end

      def normalized_keys(definition, connection)
        return if definition.columns.include?(nil)

        keys = if connection.adapter_name == 'SQLite'
                 sqlite_index_keys(definition, connection)
               elsif Helper::POSTGRESQL_ADAPTERS.include?(connection.adapter_name.downcase)
                 postgresql_index_keys(definition, connection)
               end
        IndexKeys.new(keys, keys.uniq) if keys
      end

      def raw_keys(definition)
        columns = Helper.extract_index_columns(definition.columns)
        IndexKeys.new(columns, columns)
      end

      def sqlite_index_keys(definition, connection)
        rows = connection.select_all("PRAGMA index_xinfo(#{connection.quote(definition.name)})")
        keys = rows.select { |row| row['key'] == 1 }.map { |row| row.values_at('name', 'coll', 'desc') }
        keys if keys.map(&:first) == definition.columns
      end

      def postgresql_index_keys(definition, connection)
        key_count = definition.columns.size
        rows = connection.select_rows(<<~SQL)
          SELECT idx.indkey[pos], idx.indcollation[pos], idx.indclass[pos], idx.indoption[pos]
          FROM pg_catalog.pg_index idx JOIN pg_catalog.pg_class cls ON cls.oid = idx.indexrelid
          CROSS JOIN generate_series(0, #{key_count - 1}) AS keys(pos)
          WHERE idx.indrelid = #{connection.quote(connection.quote_table_name(model.table_name))}::regclass
            AND cls.relname = #{connection.quote(definition.name)}
            AND idx.indnatts = #{key_count} AND idx.indclass[pos] <> 0
          ORDER BY pos
        SQL

        rows if rows.size == key_count && rows.all? { |key| key.first.to_i.positive? }
      end
    end
  end
end
