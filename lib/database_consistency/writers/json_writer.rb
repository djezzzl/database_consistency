# frozen_string_literal: true

require 'json'

module DatabaseConsistency
  module Writers
    # A versioned projection of the shared report contract.
    class JsonWriter
      FIELDS = %i[
        checker_name table_or_model_name column_or_attribute_name status error_slug error_message
      ].freeze

      def self.write(reports, errors: [], output: $stdout)
        findings = reports.map do |report|
          FIELDS.each_with_object({}) { |field, finding| finding[field] = report.public_send(field) }
        end
        failures = errors.map { |error| { class: error.class.name, message: error.message } }
        output.puts(JSON.generate(version: 1, findings: findings, errors: failures))
      end
    end
  end
end
