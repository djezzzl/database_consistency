# frozen_string_literal: true

RSpec.shared_examples 'unknown SQLite index metadata' do
  %w[index another_index].permutation do |name, other_name|
    %i[null absent].each do |state|
      it "skips redundancy when #{name} has #{state} SQL metadata" do
        model.connection_pool.with_connection do |conn|
          allow(conn).to receive(:select_rows).and_call_original
          expect(conn).to receive(:select_rows)
            .with(/SELECT name, sql FROM sqlite_master/i)
            .and_wrap_original do |original, sql|
              rows = original.call(sql).to_h
              expect(rows.fetch(other_name)).to match(/\ACREATE (?:UNIQUE )?INDEX/i)
              expect(rows.fetch(name)).to be_a(String)
              if state == :null
                rows[name] = nil
              else
                rows.delete(name)
              end
              rows.to_a
            end

          expect(checker.report).to have_attributes(
            status: :ok,
            covered_index_name: nil,
            error_slug: nil,
            error_message: nil
          )
        end
      end
    end
  end
end
