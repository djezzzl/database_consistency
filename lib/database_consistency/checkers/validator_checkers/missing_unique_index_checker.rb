# frozen_string_literal: true

module DatabaseConsistency
  module Checkers
    # This class checks if uniqueness validator has unique index in the database
    class MissingUniqueIndexChecker < ValidatorChecker
      Report = ReportBuilder.define(
        DatabaseConsistency::Report,
        :table_name,
        :columns,
        :index_where,
        :index_where_error,
        :index_where_review
      )

      def column_or_attribute_name
        @column_or_attribute_name ||= Helper.uniqueness_validator_columns(attribute, validator, model).join('+')
      end

      private

      # We skip check when:
      #  - validator is not a uniqueness validator
      def preconditions
        validator.kind == :uniqueness
      end

      # Table of possible statuses
      # | unique index | status |
      # | ------------ | ------ |
      # | persisted    | ok     |
      # | missing      | fail   |
      def check
        if unique_index || primary_key_covers_validation?
          report_template(:ok)
        else
          report_template(:fail, error_slug: :missing_unique_index, **partial_index_attributes)
        end
      end

      def report_template(status, error_slug: nil, **partial_index)
        Report.new(
          status: status,
          error_slug: error_slug,
          error_message: nil,
          table_name: model.table_name,
          columns: sorted_uniqueness_validator_columns,
          index_where: partial_index[:index_where],
          index_where_error: partial_index[:index_where_error],
          index_where_review: partial_index.fetch(:index_where_review, false),
          **report_attributes
        )
      end

      # A validator with `conditions` needs a partial unique index: a full one
      # would reject rows the validation allows.
      def partial_index_attributes
        conditions = validator.options[:conditions]
        return {} if conditions.nil?
        return { index_where_error: 'the database does not support partial indexes' } unless partial_index_supported?

        where_sql = Helper.partial_index_where_sql(model, conditions)
        if where_sql
          return { index_where: where_sql, index_where_review: !Helper.simple_conditions?(model, conditions) }
        end

        { index_where_error: 'the uniqueness conditions cannot be translated into an index WHERE clause' }
      end

      def partial_index_supported?
        model.connection_pool.with_connection(&:supports_partial_index?)
      end

      def unique_index
        @unique_index ||= model.connection_pool.with_connection { |conn| conn.indexes(model.table_name) }
                               .find { |index| index_matches?(index) }
      end

      def index_matches?(index)
        index.unique &&
          Helper.extract_index_columns(index.columns).sort == sorted_uniqueness_validator_columns &&
          Helper.conditions_match_index?(model, attribute, validator, index.where)
      end

      def primary_key_covers_validation?
        primary_key = model.connection_pool.with_connection { |conn| conn.primary_key(model.table_name) }

        return false if primary_key.blank?

        sorted_uniqueness_validator_columns == Helper.extract_columns(primary_key).sort
      end

      def sorted_uniqueness_validator_columns
        @sorted_uniqueness_validator_columns ||= Helper.sorted_uniqueness_validator_columns(attribute, validator, model)
      end
    end
  end
end
