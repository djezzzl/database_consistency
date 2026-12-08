# frozen_string_literal: true

RSpec.describe 'Report database model', :sqlite, :mysql, :postgresql do
  let!(:user_class) { define_class('User', :users) { |klass| klass.has_many :companies } }
  let!(:company_class) { define_class('Company', :companies) { |klass| klass.belongs_to :user } }

  before do
    define_database do
      create_table :users
      create_table :companies do |t|
        t.boolean :active
        t.bigint :user_id
      end
    end
  end

  it 'uses the checked model by default and is not serialized' do
    report = DatabaseConsistency::Checkers::ThreeStateBooleanChecker.new(
      company_class, company_class.columns.find { |column| column.name == 'active' }
    ).report

    expect(report.database_model).to eq(company_class)
    expect(report.to_h).not_to include(:database_model)
  end

  it 'uses the associated model for a missing has_many index' do
    association = user_class.reflect_on_association(:companies)
    report = DatabaseConsistency::Checkers::MissingIndexChecker.new(user_class, association).report

    expect(report).to have_attributes(error_slug: :association_missing_index, database_model: company_class)
  end

  it 'uses the model owning the foreign key for inconsistent types' do
    has_many = user_class.reflect_on_association(:companies)
    belongs_to = company_class.reflect_on_association(:user)

    expect(DatabaseConsistency::Checkers::ForeignKeyTypeChecker.new(user_class, has_many).report.database_model)
      .to eq(company_class)
    expect(DatabaseConsistency::Checkers::ForeignKeyTypeChecker.new(company_class, belongs_to).report.database_model)
      .to eq(company_class)
  end
end
