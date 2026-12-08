# frozen_string_literal: true

require 'json'

module DatabaseConsistency
  module Writers
    # A versioned projection of the shared report contract.
    class JsonWriter
      FIELDS = %i[
        checker_name table_or_model_name column_or_attribute_name status error_slug error_message
      ].freeze

      def self.write(reports, errors: [], output: $stdout, coverage: nil)
        findings = reports.map do |report|
          FIELDS.each_with_object({}) { |field, finding| finding[field] = json_text(report.public_send(field)) }
        end
        failures = errors.map { |error| { class: error.class.name, message: json_text(error.message) } }
        document = { version: 1, findings: findings, errors: failures }
        document[:coverage] = coverage if coverage
        output.puts(JSON.generate(document))
      end

      def self.json_text(value)
        return value unless value.is_a?(String) || value.is_a?(Symbol)

        value.to_s.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).scrub
      end
      private_class_method :json_text
    end
  end
end
