# frozen_string_literal: true

module DatabaseConsistency
  module Checkers
    # The base class for index checkers
    class IndexChecker < BaseChecker
      # A byte order mark separates tokens, but is valid inside a SQLite identifier.
      SQLITE_INDEX_TOKEN = %r{
        "(?:""|[^"])*" | '(?:''|[^'])*' | `(?:``|[^`])*` | \[[^\]]*\] |
        --[^\n]* | /\*.*?\*/ | \uFEFF | [\w$[:^ascii:]]+
      }mx.freeze

      attr_reader :model, :index

      def self.processor
        Processors::IndexesProcessor
      end

      def initialize(model, index)
        super()
        @model = model
        @index = index
      end

      def column_or_attribute_name
        @column_or_attribute_name ||= index.name.to_s
      end

      def table_or_model_name
        @table_or_model_name ||= model.name.to_s
      end

      private

      def comparable_indexes
        model.connection_pool.with_connection do |conn|
          indexes = conn.indexes(model.table_name)
          conn.adapter_name == 'SQLite' ? comparable_sqlite_indexes(conn, indexes) : indexes
        end
      end

      # SQLite index metadata omits collations, so skip explicit collations and unknown definitions.
      def comparable_sqlite_indexes(conn, indexes)
        # Unqualified PRAGMA index_info can resolve a same-named temp index on a different table.
        sql = "SELECT name, sql FROM sqlite_master WHERE type = 'index' " \
              "AND tbl_name = #{conn.quote(model.table_name)} COLLATE NOCASE " \
              'AND NOT EXISTS (SELECT 1 FROM sqlite_temp_master ' \
              "WHERE type = 'index' AND name = sqlite_master.name COLLATE NOCASE)"
        allowed = conn.select_rows(sql).to_h.select do |_, definition|
          definition&.scan(SQLITE_INDEX_TOKEN)&.none? { |token| token.casecmp?('COLLATE') }
        end
        return [] unless allowed.key?(index.name)

        indexes.select { |another_index| allowed.key?(another_index.name) }
      end
    end
  end
end
