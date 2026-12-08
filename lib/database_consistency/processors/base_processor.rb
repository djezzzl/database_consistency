# frozen_string_literal: true

module DatabaseConsistency
  # The module for processors
  module Processors
    def self.reports(configuration, only_checkers: nil)
      reports = BaseProcessor.descendants.flat_map do |processor|
        build_processor(processor, configuration, only_checkers).reports
      end
      return reports unless only_checkers

      reports.select { |report| only_checkers.include?(report.checker_name) }
    end

    def self.build_processor(processor, configuration, only_checkers)
      return processor.new(configuration) unless only_checkers && accepts_only_checkers?(processor)

      processor.new(configuration, only_checkers: only_checkers)
    end

    # Custom processors with a legacy constructor are built as before; their reports are filtered by name instead.
    def self.accepts_only_checkers?(processor)
      processor.instance_method(:initialize).parameters.any? do |type, name|
        type == :keyrest || (%i[key keyreq].include?(type) && name == :only_checkers)
      end
    end

    # The base class for processors
    class BaseProcessor
      def self.checkers
        @checkers ||= Set.new
      end

      attr_reader :configuration, :only_checkers

      # @param [DatabaseConsistency::Configuration] configuration
      # @param [Array<String>, nil] only_checkers names of the checkers to run, all when nil
      def initialize(configuration = nil, only_checkers: nil)
        @configuration = configuration || Configuration.new
        @only_checkers = only_checkers
      end

      # @return [Array<Hash>]
      def reports(catch_errors: true)
        return [] if only_checkers && self.class.checkers.any? && enabled_checkers.empty?

        @reports ||= check
      rescue StandardError => e
        raise e unless catch_errors

        RescueError.call(e)
        []
      end

      # @return [Array<Class>]
      def enabled_checkers
        self.class.checkers.select do |checker|
          checker.enabled?(configuration) && selected?(checker)
        end
      end

      private

      def selected?(checker)
        only_checkers.nil? || only_checkers.include?(checker.checker_name)
      end

      def check
        raise NotImplementedError
      end
    end
  end
end
