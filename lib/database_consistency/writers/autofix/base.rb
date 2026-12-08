# frozen_string_literal: true

module DatabaseConsistency
  module Writers
    module Autofix
      class Base # :nodoc:
        attr_reader :report

        def initialize(report)
          @report = report
        end

        # Returns why the offense cannot be fixed automatically, or nil.
        def skip_reason
          nil
        end
      end
    end
  end
end
