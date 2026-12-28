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
        clause_equals?(another_index) && include_index_as_prefix?(another_index) && outranks?(another_index)
      end

      def clause_equals?(another_index)
        another_index.where == index.where
      end

      # Repeated columns add nothing to the key, so the covered index is compared without them.
      # The covering index keeps its real prefix: (a, a, b) does not cover (a, b).
      def include_index_as_prefix?(another_index)
        columns = columns_of(index)
        another_columns = columns_of(another_index)
        candidates = [columns]
        candidates << columns.uniq if plain_keys?(index, another_index)
        candidates.any? { |candidate| candidate == another_columns.first(candidate.size) }
      end

      # A non-unique index is reported in favor of a unique one, a longer index it is a one-way raw prefix of,
      # or a higher-ranked one. This keeps one survivor among indexes that cover each other.
      def outranks?(another_index)
        another_index.unique || extends?(another_index) || (rank(another_index) <=> rank(index)).to_i.negative?
      end

      def extends?(another_index)
        columns = columns_of(index)
        another_columns = columns_of(another_index)
        columns.size < another_columns.size && columns == another_columns.first(columns.size) &&
          another_columns.uniq != columns.first(another_columns.uniq.size)
      end

      def rank(definition)
        columns = columns_of(definition)
        distinct_prefix = (0..columns.size).take_while { |size| columns.first(size).uniq.size == size }.last
        [-columns.uniq.size, -distinct_prefix, columns.size, definition.name]
      end

      # Without the opclasses reader (ActiveRecord < 5.2), key options are unknown, so nothing is deduplicated.
      def plain_keys?(*definitions)
        definitions.all? do |definition|
          columns = definition.columns
          columns.is_a?(Array) && !columns.include?(nil) && default_key_options?(definition)
        end
      end

      def default_key_options?(definition)
        definition.respond_to?(:opclasses) && PLAIN_KEY_OPTIONS.none? do |option|
          definition.respond_to?(option) && definition.public_send(option).present?
        end
      end

      def columns_of(definition)
        Helper.extract_index_columns(definition.columns)
      end
    end
  end
end
