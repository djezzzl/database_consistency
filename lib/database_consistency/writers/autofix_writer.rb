# frozen_string_literal: true

module DatabaseConsistency
  # The module contains formatters
  module Writers
    # The simplest formatter
    class AutofixWriter < BaseWriter
      UnknownCheckerError = Class.new(StandardError)

      SLUG_TO_GENERATOR = {
        association_missing_index: Autofix::AssociationMissingIndex,
        association_missing_null_constraint: Autofix::NullConstraintMissing,
        association_foreign_type_missing_null_constraint: Autofix::NullConstraintMissing,
        has_one_missing_unique_index: Autofix::HasOneMissingUniqueIndex,
        inconsistent_types: Autofix::InconsistentTypes,
        missing_foreign_key: Autofix::MissingForeignKey,
        missing_unique_index: Autofix::MissingUniqueIndex,
        null_constraint_missing: Autofix::NullConstraintMissing,
        redundant_index: Autofix::RedundantIndex,
        redundant_unique_index: Autofix::RedundantIndex,
        small_primary_key: Autofix::InconsistentTypes,
        three_state_boolean: Autofix::NullConstraintMissing
      }.freeze

      class << self
        def validate_scope!(scope)
          return if scope.nil?

          known = concrete_checker_names
          unknown = scope - known
          return if unknown.empty?

          raise UnknownCheckerError,
                "unknown checker(s): #{unknown.join(', ')}. Known: #{known.join(', ')}"
        end

        private

        def concrete_checker_names
          Checkers::BaseChecker.descendants
                               .reject { |checker| checker.superclass == Checkers::BaseChecker }
                               .map(&:checker_name)
                               .uniq
                               .sort
        end
      end

      def write
        skipped, fixable = unique_generators.partition(&:skip_reason)
        fixable.each(&:fix!)
        skipped.each { |generator| report_skipped(generator) }
        report_unsupported
      end

      private

      def failing_reports
        @failing_reports ||= results.select(&method(:fix?))
      end

      def unique_generators
        failing_reports
          .map(&method(:generator))
          .compact
          .uniq(&method(:unique_key))
      end

      def report_skipped(generator)
        report = generator.report
        puts "Skipping autofix for #{report.checker_name} #{report.table_or_model_name} " \
             "#{report.column_or_attribute_name}: #{generator.skip_reason}"
      end

      def report_unsupported
        failing_reports
          .reject { |report| SLUG_TO_GENERATOR.key?(report.error_slug) }
          .group_by { |report| [report.checker_name, report.error_slug] }
          .each do |(checker_name, error_slug), reports|
            puts "Skipping #{reports.size} #{checker_name} offense(s) (#{error_slug}): no autofix is available"
          end
      end

      def fix?(report)
        report.status == :fail && scoped?(report)
      end

      def scoped?(report)
        return true if opts.nil?

        opts.include?(report.checker_name)
      end

      def generator(report)
        klass = SLUG_TO_GENERATOR[report.error_slug]
        klass&.new(report, config: config)
      end

      # The same change may be needed in tables with equal names in different databases.
      # A skipped database must not hide the same change for a database that runs migrations.
      def unique_key(generator)
        [generator.class, generator.attributes, generator.migrations_directory, generator.migratable_database?,
         generator.skip_reason]
      end
    end
  end
end
