# frozen_string_literal: true

module DatabaseConsistency
  Report = ReportBuilder.define(
    Class.new do
      # The Active Record class whose database owns the reported table.
      # It is runtime context for autofix and is not part of the serialized report.
      attr_accessor :database_model
    end,
    :checker_name,
    :table_or_model_name,
    :column_or_attribute_name,
    :status,
    :error_slug,
    :error_message
  )
end
