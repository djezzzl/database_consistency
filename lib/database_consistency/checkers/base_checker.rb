# frozen_string_literal: true

module DatabaseConsistency
  module Checkers
    # The base class for checkers
    class BaseChecker
      # @param [DatabaseConsistency::Configuration]
      #
      # @return [Boolean]
      def self.enabled?(configuration)
        configuration.enabled?('DatabaseConsistencyCheckers', checker_name)
      end

      def self.inherited(subclass)
        super

        return if subclass.superclass.name == 'DatabaseConsistency::Checkers::BaseChecker'

        processor = subclass.processor
        processor.checkers << subclass
      end

      # @return [Array<String>] names of every concrete checker
      def self.concrete_names
        descendants.reject { |checker| checker.superclass == BaseChecker }.map(&:checker_name).uniq.sort
      end

      # @param [Array<String>, nil] names
      #
      # @raise [DatabaseConsistency::Errors::UnknownChecker]
      def self.validate_names!(names)
        return if names.nil?

        known = concrete_names
        unknown = names - known
        return if unknown.empty?

        raise Errors::UnknownChecker, "unknown checker(s): #{unknown.join(', ')}. Known: #{known.join(', ')}"
      end

      # @return [String]
      def self.checker_name
        @checker_name ||= name.demodulize
      end

      # @param [Boolean] catch_errors
      #
      # @return [Hash, File, nil]
      def report(catch_errors: true)
        return unless preconditions

        @report ||= with_database_model(check)
      rescue StandardError => e
        raise e unless catch_errors

        RescueError.call(e)
      end

      # @return [Hash, File, nil]
      def report_if_enabled?(configuration)
        report if enabled?(configuration)
      end

      # @param [DatabaseConsistency::Configuration] configuration
      #
      # @return [Boolean]
      def enabled?(configuration)
        configuration.enabled?(table_or_model_name, column_or_attribute_name, checker_name)
      end

      private

      def check
        raise NotImplementedError
      end

      def preconditions
        raise NotImplementedError
      end

      attr_reader :table_or_model, :column_or_attribute, :opts

      # @return [String]
      def checker_name
        @checker_name ||= self.class.checker_name
      end

      def table_or_model_name
        raise NotImplementedError
      end

      # @return [Class, nil] the model whose database owns the table an autofix migration would change
      def database_model
        model if respond_to?(:model, true)
      end

      def with_database_model(result)
        Array(result).each do |report|
          report.database_model ||= database_model if report.respond_to?(:database_model=)
        end
        result
      end

      def column_or_attribute_name
        raise NotImplementedError
      end

      # @return [DatabaseConsistency::Report]
      def report_template(status, error_slug: nil, error_message: nil)
        Report.new(
          status: status,
          error_slug: error_slug,
          error_message: error_message,
          **report_attributes
        )
      end

      def report_attributes
        {
          checker_name: checker_name,
          table_or_model_name: table_or_model_name,
          column_or_attribute_name: column_or_attribute_name
        }
      end
    end
  end
end
