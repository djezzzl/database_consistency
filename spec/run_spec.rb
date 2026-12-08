# frozen_string_literal: true

require 'json'
require 'securerandom'
require 'stringio'
require 'tmpdir'
require 'yaml'

RSpec.describe DatabaseConsistency, '.run', :sqlite, :mysql, :postgresql do
  # Unique names keep classes left over from earlier examples out of the audit.
  let(:suffix) { SecureRandom.hex(4) }
  let(:author_name) { "RunAuthor#{suffix}" }
  let(:post_name) { "RunPost#{suffix}" }
  let(:ghost_name) { "RunGhost#{suffix}" }
  let(:settings) { {} }

  # These variables override the settings in the audit config.
  around do |example|
    overrides = ENV.to_h.slice('COLOR', 'LOG_LEVEL')
    overrides.each_key { |key| ENV.delete(key) }
    Dir.mktmpdir('database-consistency-run') do |directory|
      Dir.chdir(directory) { example.run }
    end
  ensure
    ENV.update(overrides)
  end

  after do
    [author_name, post_name, ghost_name].each do |name|
      Object.send(:remove_const, name) if Object.const_defined?(name)
    end
  end

  # Audits only this spec's models, as a project would with a wildcard rule.
  def write_config
    audited = [author_name, post_name, ghost_name]
    config = { '*' => { 'enabled' => false }, 'DatabaseConsistencyCheckers' => {} }
    config['DatabaseConsistencySettings'] = settings
    audited.each { |key| config[key] = { 'enabled' => true } }
    File.write('audit.yml', config.to_yaml)
    'audit.yml'
  end

  def define_model(name, table, &block)
    Object.const_set(name, Class.new(ActiveRecord::Base) { self.table_name = table })
    Object.const_get(name).class_eval(&block) if block
  end

  def define_status_enum(klass)
    if ActiveRecord::VERSION::MAJOR >= 8
      klass.enum :status, { draft: 0, published: 1 }
    else
      klass.enum status: { draft: 0, published: 1 }
    end
  end

  def run_audit(*args, **opts)
    code = nil
    stdout = capture_stdout { code = described_class.run(*args, **opts) }
    [code, stdout]
  end

  def capture_stdout
    original = $stdout
    $stdout = StringIO.new
    yield
    $stdout.string
  ensure
    $stdout = original
  end

  context 'with an inconsistent schema' do
    before do
      # ForeignKeyCascadeChecker reads foreign keys, which the AR 4.2 SQLite adapter does not implement.
      skip('older versions are not supported with sqlite3') if ActiveRecord::VERSION::MAJOR < 5 && adapter == 'sqlite3'

      define_database do
        create_table :run_authors do |t|
          t.string :name
          t.boolean :active
        end
        create_table :run_posts do |t|
          t.integer :author_id
          t.string :title
          t.string :status
          t.index :title
          t.index %i[title author_id]
        end
      end

      post_class = post_name
      enum_definer = method(:define_status_enum)
      define_model(author_name, :run_authors) do
        validates :name, presence: true
        has_many :posts, class_name: post_class, foreign_key: :author_id
      end
      define_model(post_name, :run_posts) { enum_definer.call(self) }
      define_model(ghost_name, :run_ghosts)
    end

    it 'prints every failing check and exits with a failure code' do
      code, stdout = run_audit(write_config)

      expect(code).to eq(1)
      expect(stdout).to include(
        "ColumnPresenceChecker fail #{author_name} name column should be NOT NULL",
        "ThreeStateBooleanChecker fail #{author_name} active boolean column should be NOT NULL",
        "MissingIndexChecker fail #{author_name} posts associated model should have an index in the database",
        "EnumTypeChecker fail #{post_name} status enum values have Integer types but the column has string type",
        "MissingTableChecker fail #{ghost_name} self should have a corresponding table in the database",
        "RedundantIndexChecker fail #{post_name} index_run_posts_on_title " \
        'index is redundant because index_run_posts_on_title_and_author_id covers it'
      )
    end

    it 'writes the failures as versioned JSON when requested' do
      output = StringIO.new
      code, = run_audit(write_config, format: 'json', output: output)
      document = JSON.parse(output.string)

      expect(code).to eq(1)
      expect(document).to include('version' => 1, 'errors' => [])
      expect(document['findings']).to include(
        a_hash_including('checker_name' => 'ColumnPresenceChecker', 'table_or_model_name' => author_name,
                         'column_or_attribute_name' => 'name', 'status' => 'fail')
      )
    end

    it 'generates a TODO file that silences the current failures' do
      config = write_config
      code, stdout = run_audit(config, todo: true)

      expect(code).to eq(0)
      expect(stdout).not_to include('fail')
      todo = YAML.safe_load(File.read('.database_consistency.todo.yml'))
      expect(todo.dig(author_name, 'name', 'ColumnPresenceChecker')).to eq('enabled' => false)
      expect(todo.dig(post_name, 'index_run_posts_on_title', 'RedundantIndexChecker')).to eq('enabled' => false)

      expect(run_audit([config, '.database_consistency.todo.yml']).first).to eq(0)
    end

    it 'keeps an existing TODO file and writes the next one alongside it' do
      File.write('.database_consistency.todo.yml', "--- {}\n")

      run_audit(write_config, todo: true)

      expect(File.read('.database_consistency.todo.yml')).to eq("--- {}\n")
      expect(YAML.safe_load(File.read('.database_consistency.todo1.yml'))).to include(author_name)
    end
  end

  context 'when the log level is DEBUG' do
    let(:settings) { { 'log_level' => 'DEBUG' } }

    before do
      define_database do
        create_table :run_authors do |t|
          t.string :name, null: false
        end
      end

      define_model(author_name, :run_authors) { validates :name, presence: true }
    end

    it 'also prints passing checks' do
      _code, stdout = run_audit(write_config)

      expect(stdout).to include("ColumnPresenceChecker ok #{author_name} name")
    end

    context 'when color is enabled' do
      let(:settings) { { 'log_level' => 'DEBUG', 'color' => true } }

      it 'colors the status, model and attribute' do
        _code, stdout = run_audit(write_config)

        expect(stdout).to include("ColumnPresenceChecker \e[32mok\e[0m \e[34m#{author_name}\e[0m \e[33mname\e[0m")
      end
    end
  end
end
