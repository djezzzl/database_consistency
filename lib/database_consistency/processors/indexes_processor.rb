# frozen_string_literal: true

module DatabaseConsistency
  module Processors
    # The class to process indexes
    class IndexesProcessor < BaseProcessor
      private

      def check # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
        Helper.parent_models(configuration).flat_map do |model|
          DebugContext.with(model: model.name) do
            indexes = model.connection_pool.with_connection { |conn| conn.indexes(model.table_name) }

            indexes.flat_map do |index|
              DebugContext.with(index: index.name) do
                enabled_checkers.flat_map do |checker_class|
                  DebugContext.with(checker: checker_class) do
                    checker = checker_class.new(model, index)
                    checker.indexes = indexes if checker.is_a?(Checkers::IndexChecker)
                    checker.report_if_enabled?(configuration)
                  end
                end
              end
            end
          end
        end.compact
      end
    end
  end
end
