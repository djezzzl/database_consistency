# frozen_string_literal: true

require 'active_record'

require 'database_consistency/version'
require 'database_consistency/helper'
require 'database_consistency/helper/parentheses'
require 'database_consistency/helper/and_clauses'
require 'database_consistency/files_helper'
require 'database_consistency/prism_helper'
require 'database_consistency/configuration'
require 'database_consistency/rescue_error'
require 'database_consistency/errors'
require 'database_consistency/report_builder'
require 'database_consistency/report'
require 'database_consistency/debug_context'

require 'database_consistency/writers/base_writer'
require 'database_consistency/writers/todo_writer'

require 'database_consistency/writers/simple/base'
require 'database_consistency/writers/simple/default_message'
require 'database_consistency/writers/simple/inconsistent_types'
require 'database_consistency/writers/simple/null_constraint_association_misses_validator'
require 'database_consistency/writers/simple/redundant_index'
require 'database_consistency/writers/simple/missing_foreign_key_cascade'
require 'database_consistency/writers/simple/redundant_unique_index'
require 'database_consistency/writers/simple/association_missing_index'
require 'database_consistency/writers/simple/association_missing_null_constraint'
require 'database_consistency/writers/simple/association_foreign_type_missing_null_constraint'
require 'database_consistency/writers/simple/has_one_missing_unique_index'
require 'database_consistency/writers/simple/length_validator_lower_limit'
require 'database_consistency/writers/simple/length_validator_greater_limit'
require 'database_consistency/writers/simple/length_validator_missing'
require 'database_consistency/writers/simple/missing_foreign_key'
require 'database_consistency/writers/simple/missing_unique_index'
require 'database_consistency/writers/simple/missing_uniqueness_validation'
require 'database_consistency/writers/simple/null_constraint_misses_validator'
require 'database_consistency/writers/simple/null_constraint_missing'
require 'database_consistency/writers/simple/possible_null'
require 'database_consistency/writers/simple/numericality_check_constraint_missing'
require 'database_consistency/writers/simple/small_primary_key'
require 'database_consistency/writers/simple/inconsistent_enum_type'
require 'database_consistency/writers/simple/enum_values_inconsistent_with_ar_enum'
require 'database_consistency/writers/simple/enum_values_inconsistent_with_inclusion'
require 'database_consistency/writers/simple/redundant_case_insensitive_option'
require 'database_consistency/writers/simple/three_state_boolean'
require 'database_consistency/writers/simple/missing_association_class'
require 'database_consistency/writers/simple/missing_table'
require 'database_consistency/writers/simple/implicit_order_column_missing'
require 'database_consistency/writers/simple/missing_dependent_destroy'
require 'database_consistency/writers/simple/polymorphic_association_nullability_mismatch'
require 'database_consistency/writers/simple/missing_index_find_by'
require 'database_consistency/writers/simple/view_missing_primary_key'
require 'database_consistency/writers/simple/view_primary_key_column_missing'
require 'database_consistency/writers/simple_writer'
require 'database_consistency/writers/json_writer'

require 'database_consistency/writers/autofix/helpers/migration'
require 'database_consistency/writers/autofix/base'
require 'database_consistency/writers/autofix/migration_base'
require 'database_consistency/writers/autofix/missing_foreign_key'
require 'database_consistency/writers/autofix/inconsistent_types'
require 'database_consistency/writers/autofix/association_missing_index'
require 'database_consistency/writers/autofix/has_one_missing_unique_index'
require 'database_consistency/writers/autofix/missing_unique_index'
require 'database_consistency/writers/autofix/redundant_index'
require 'database_consistency/writers/autofix/null_constraint_missing'
require 'database_consistency/writers/autofix_writer'

require 'database_consistency/databases/factory'
require 'database_consistency/databases/types/base'
require 'database_consistency/databases/types/sqlite'

require 'database_consistency/processors/base_processor'
require 'database_consistency/processors/enums_processor'
require 'database_consistency/processors/associations_processor'
require 'database_consistency/processors/validators_processor'
require 'database_consistency/processors/columns_processor'
require 'database_consistency/processors/validators_fractions_processor'
require 'database_consistency/processors/indexes_processor'
require 'database_consistency/processors/models_processor'

require 'database_consistency/checkers/base_checker'

require 'database_consistency/checkers/enum_checkers/enum_checker'
require 'database_consistency/checkers/enum_checkers/enum_type_checker'

require 'database_consistency/checkers/model_checkers/model_checker'
require 'database_consistency/checkers/model_checkers/missing_table_checker'
require 'database_consistency/checkers/model_checkers/view_primary_key_checker'

require 'database_consistency/checkers/association_checkers/association_checker'
require 'database_consistency/checkers/association_checkers/missing_index_checker'
require 'database_consistency/checkers/association_checkers/foreign_key_checker'
require 'database_consistency/checkers/association_checkers/foreign_key_type_checker'
require 'database_consistency/checkers/association_checkers/foreign_key_cascade_checker'
require 'database_consistency/checkers/association_checkers/missing_association_class_checker'
require 'database_consistency/checkers/association_checkers/missing_dependent_destroy_checker'
require 'database_consistency/checkers/association_checkers/polymorphic_association_nullability_checker'

require 'database_consistency/checkers/column_checkers/column_checker'
require 'database_consistency/checkers/column_checkers/null_constraint_checker'
require 'database_consistency/checkers/column_checkers/length_constraint_checker'
require 'database_consistency/checkers/column_checkers/primary_key_type_checker'
require 'database_consistency/checkers/column_checkers/enum_value_checker'
require 'database_consistency/checkers/column_checkers/three_state_boolean_checker'
require 'database_consistency/checkers/column_checkers/implicit_ordering_checker'
require 'database_consistency/checkers/column_checkers/missing_index_find_by_checker'

require 'database_consistency/checkers/validator_checkers/validator_checker'
require 'database_consistency/checkers/validator_checkers/missing_unique_index_checker'
require 'database_consistency/checkers/validator_checkers/case_sensitive_unique_validation_checker'

require 'database_consistency/checkers/validators_fraction_checkers/validators_fraction_checker'
require 'database_consistency/checkers/validators_fraction_checkers/column_presence_checker'
require 'database_consistency/checkers/validators_fraction_checkers/numericality_constraint_checker'

require 'database_consistency/checkers/index_checkers/index_checker'
require 'database_consistency/checkers/index_checkers/unique_index_checker'
require 'database_consistency/checkers/index_checkers/redundant_index_checker'
require 'database_consistency/checkers/index_checkers/redundant_unique_index_checker'

# The root module
module DatabaseConsistency
  class << self
    def run(*args, **opts) # rubocop:disable Metrics/MethodLength
      configuration = Configuration.new(*args)

      only_checkers = prepare_selection(opts)

      reports = Processors.reports(configuration, only_checkers: only_checkers)

      if opts[:autofix]
        Writers::AutofixWriter.write(reports, config: configuration, opts: opts[:only_checkers])

        0
      elsif opts[:todo]
        Writers::TodoWriter.write(reports, config: configuration)

        0
      else
        write_audit(reports, configuration, opts)

        reports.any? { |report| report.status == :fail } || !RescueError.empty? ? 1 : 0
      end
    end

    private

    def prepare_selection(opts)
      names = validated_only_checkers(opts[:only_checkers], autofix: opts[:autofix], todo: opts[:todo])
      return names if names.nil? || opts[:autofix]

      notice = limited_coverage_notice(names)
      opts[:format] == 'json' ? warn(notice) : puts(notice)
      names
    end

    def validated_only_checkers(names, autofix:, todo:)
      return if names.nil?

      raise ArgumentError, 'only_checkers cannot be combined with todo' if todo && !autofix

      raise Errors::UnknownChecker, 'no checkers specified for --only-checkers' if names.empty? && !autofix

      Checkers::BaseChecker.validate_names!(names)
      names
    end

    def limited_coverage_notice(names)
      "Limited audit: only #{names.join(', ')} selected (checkers disabled in the configuration still do not run); " \
        'all other checkers were skipped. A passing result does not cover them.'
    end

    def write_audit(reports, configuration, opts)
      if opts[:format] == 'json'
        coverage = opts[:only_checkers] ? { only_checkers: opts[:only_checkers] } : nil
        Writers::JsonWriter.write(reports, errors: RescueError.errors, output: opts.fetch(:output, $stdout),
                                           coverage: coverage)
      else
        Writers::SimpleWriter.write(reports, config: configuration)
      end
    end
  end
end
