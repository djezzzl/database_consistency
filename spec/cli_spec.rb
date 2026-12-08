# frozen_string_literal: true

require 'json'
require 'open3'
require 'tmpdir'
require 'fileutils'

RSpec.describe 'database_consistency CLI', :sqlite, :mysql, :postgresql do
  let(:executable) { File.expand_path('../bin/database_consistency', __dir__) }
  let(:library) { File.expand_path('../lib', __dir__) }

  around do |example|
    Dir.mktmpdir('database-consistency-cli') do |directory|
      @directory = directory
      FileUtils.mkdir_p(File.join(directory, 'config'))
      File.write(File.join(directory, 'config/boot.rb'), <<~RUBY)
        require 'logger'
        require 'active_support'
        require 'active_support/core_ext/class/subclasses'
        puts 'Booting application'
      RUBY
      example.run
    end
  end

  def run_cli(*arguments, environment: '')
    File.write(File.join(@directory, 'config/environment.rb'), environment)
    Open3.capture3({ 'RUBYLIB' => library }, RbConfig.ruby, executable, *arguments, chdir: @directory)
  end

  def custom_processor(status)
    <<~RUBY
      require 'database_consistency'
      STDOUT.puts 'Loading models'
      class CustomProcessor < DatabaseConsistency::Processors::BaseProcessor
        def check
          [DatabaseConsistency::Report.new(
            checker_name: 'CustomChecker', table_or_model_name: 'Widget',
            column_or_attribute_name: 'code', status: :#{status},
            error_slug: :custom_issue, error_message: "Custom message\\nwith details"
          )]
        end
      end
    RUBY
  end

  it 'reserves stdout for an empty versioned document and redirects startup diagnostics' do
    stdout, stderr, status = run_cli('--format=json')

    expect(JSON.parse(stdout)).to eq('version' => 1, 'findings' => [], 'errors' => [])
    expect(stderr).to include('Booting application', 'No configuration files were provided')
    expect(status.exitstatus).to eq(0)
  end

  it 'keeps JSON stdout parseable with --only-checkers and reports the limited coverage' do
    stdout, stderr, status = run_cli('--format=json', '--only-checkers=ColumnPresenceChecker')

    expect(JSON.parse(stdout)).to eq('version' => 1, 'findings' => [], 'errors' => [],
                                     'coverage' => { 'only_checkers' => ['ColumnPresenceChecker'] })
    expect(stderr).to include('Limited audit: only ColumnPresenceChecker selected')
    expect(status.exitstatus).to eq(0)
  end

  it 'reports unknown --only-checkers names as a JSON error' do
    stdout, _stderr, status = run_cli('--format=json', '--only-checkers=Nope')

    expect(JSON.parse(stdout).fetch('errors').first.fetch('message')).to include('Nope')
    expect(status.exitstatus).to eq(1)
  end

  it 'prints the limited audit notice in text mode and rejects unknown names' do
    stdout, _stderr, status = run_cli('--only-checkers=ColumnPresenceChecker')
    expect(stdout).to include('Limited audit: only ColumnPresenceChecker selected')
    expect(status.exitstatus).to eq(0)

    _stdout, stderr, status = run_cli('--only-checkers=Nope')
    expect(stderr).to include('unknown checker(s): Nope')
    expect(status.exitstatus).to eq(1)
  end

  it 'exports real custom report data and preserves the failing exit status' do
    stdout, stderr, status = run_cli('--format', 'json', environment: custom_processor('fail'))

    expect(JSON.parse(stdout)).to eq(
      'version' => 1, 'errors' => [], 'findings' => [{
        'checker_name' => 'CustomChecker', 'table_or_model_name' => 'Widget',
        'column_or_attribute_name' => 'code', 'status' => 'fail',
        'error_slug' => 'custom_issue', 'error_message' => "Custom message\nwith details"
      }]
    )
    expect(stderr).to include('Loading models')
    expect(status.exitstatus).to eq(1)
  end

  it 'includes successful reports without changing their exit status' do
    stdout, _stderr, status = run_cli('--format=json', environment: custom_processor('ok'))

    expect(JSON.parse(stdout).fetch('findings').first.fetch('status')).to eq('ok')
    expect(status.exitstatus).to eq(0)
  end

  it 'keeps default text output and diagnostics on stdout' do
    stdout, stderr, status = run_cli(environment: custom_processor('fail'))

    expect(stdout).to include('Booting application', 'No configuration files were provided',
                              'CustomChecker fail Widget code Custom message')
    expect(stderr).not_to include('Booting application', 'No configuration files were provided', 'CustomChecker fail')
    expect(status.exitstatus).to eq(1)
  end

  it 'reports rescued checker execution errors rather than implying a clean audit' do
    environment = <<~RUBY
      require 'database_consistency'
      class BrokenProcessor < DatabaseConsistency::Processors::BaseProcessor
        def check
          raise 'checker exploded'
        end
      end
    RUBY
    stdout, stderr, status = run_cli('--format=json', environment: environment)

    expect(JSON.parse(stdout)).to eq(
      'version' => 1, 'findings' => [], 'errors' => [{ 'class' => 'RuntimeError', 'message' => 'checker exploded' }]
    )
    expect(stderr).to include('Some checks failed with an error')
    expect(status.exitstatus).to eq(1)
  end

  it 'reports a startup exception as JSON while keeping its diagnostic on stderr' do
    stdout, stderr, status = run_cli('--format=json', environment: "raise 'startup exploded'\n")

    expect(JSON.parse(stdout)).to eq(
      'version' => 1, 'findings' => [], 'errors' => [{ 'class' => 'RuntimeError', 'message' => 'startup exploded' }]
    )
    expect(stderr).to include('startup exploded')
    expect(status.exitstatus).to eq(1)
  end

  it 'reports exceptions containing invalid UTF-8 without breaking the JSON document' do
    stdout, _stderr, status = run_cli('--format=json', environment: "raise \"bad \\xFF message\"\n")

    expect(JSON.parse(stdout)).to eq(
      'version' => 1, 'findings' => [],
      'errors' => [{ 'class' => 'RuntimeError', 'message' => "bad \uFFFD message" }]
    )
    expect(status.exitstatus).to eq(1)
  end

  it 'reports a startup syntax error as JSON' do
    stdout, stderr, status = run_cli('--format=json', environment: "class !!!\n")

    expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('SyntaxError')
    expect(stderr).to include('syntax')
    expect(status.exitstatus).not_to eq(0)
  end

  it 'does not present an early application exit as a successful audit' do
    stdout, _stderr, status = run_cli('--format=json', environment: "exit 0\n")

    expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('SystemExit')
    expect(status.exitstatus).to eq(1)
  end

  it 'keeps explicit text mode equivalent to the default' do
    expect(run_cli('--format=text', environment: custom_processor('fail')).first).to eq(
      run_cli(environment: custom_processor('fail')).first
    )
  end

  it 'reports missing Rails boot files as JSON' do
    File.delete(File.join(@directory, 'config/boot.rb'))
    stdout, stderr, status = run_cli('--format=json')

    expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('LoadError')
    expect(stderr).to include('You must be in the root directory of a Rails project')
    expect(status.exitstatus).to eq(1)
  end

  it 'exports a built-in checker finding from a real database' do
    environment = <<~RUBY
      require 'database_consistency'
      ActiveRecord::Base.establish_connection(adapter: 'sqlite3', database: ':memory:')
      ActiveRecord::Schema.define { create_table(:widgets) { |table| table.boolean :active } }
      class Widget < ActiveRecord::Base; end
      class WidgetProcessor < DatabaseConsistency::Processors::BaseProcessor
        def check
          [DatabaseConsistency::Checkers::ThreeStateBooleanChecker.new(Widget, Widget.columns.last).report]
        end
      end
    RUBY
    stdout, stderr, status = run_cli('--format=json', environment: environment)
    finding = JSON.parse(stdout).fetch('findings').find { |item| item['checker_name'] == 'ThreeStateBooleanChecker' }

    expect(finding).to eq(
      'checker_name' => 'ThreeStateBooleanChecker', 'table_or_model_name' => 'Widget',
      'column_or_attribute_name' => 'active', 'status' => 'fail',
      'error_slug' => 'three_state_boolean', 'error_message' => nil
    )
    expect(stderr).to include('create_table')
    expect(status.exitstatus).to eq(1)
  end

  it 'keeps configuration load failures out of stdout' do
    File.write(File.join(@directory, '.database_consistency.yml'), "invalid: [\n")
    stdout, stderr, status = run_cli('--format=json')

    expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('Psych::SyntaxError')
    expect(stderr).to include('Loaded configurations')
    expect(status.exitstatus).to eq(1)
  end

  it 'reports option errors as JSON regardless of argument ordering' do
    [['--format=json', '--unknown'], ['--unknown', '--format', 'json'], ['--format=json', '--config']].each do |args|
      stdout, stderr, status = run_cli(*args)

      expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to start_with('OptionParser::')
      expect(stderr).not_to include('Booting application')
      expect(status.exitstatus).to eq(1)
    end
  end

  it 'honors the last explicit format when option parsing fails' do
    stdout, _stderr, status = run_cli('--format=json', '--format=text', '--unknown')

    expect(stdout).to eq('')
    expect(status.exitstatus).to eq(1)
  end

  it 'uses OptionParser abbreviations when reporting argument errors' do
    [['--format=j', '--unknown'], ['--unknown', '--for=json']].each do |args|
      stdout, _stderr, status = run_cli(*args)

      expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('OptionParser::InvalidOption')
      expect(status.exitstatus).to eq(1)
    end
  end

  it 'does not confuse an option value with a format flag during error recovery' do
    stdout, _stderr, status = run_cli('--config', '--format=json', '--unknown')

    expect(stdout).to eq('')
    expect(status.exitstatus).to eq(1)
  end

  it 'preserves a selected JSON format when another option consumes a text-looking value' do
    stdout, _stderr, status = run_cli('--format=json', '--config', '--format=text', '--unknown')

    expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('OptionParser::InvalidOption')
    expect(status.exitstatus).to eq(1)
  end

  it 'does not print help or hide an earlier argument error during format recovery' do
    stdout, _stderr, status = run_cli('--unknown', '--help', '--format=json')

    expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('OptionParser::InvalidOption')
    expect(status.exitstatus).to eq(1)
  end

  it 'preserves argument errors when recovery reaches automatic parser commands' do
    %w[--version --*-completion-bash=--].each do |command|
      [['--format=json', '--unknown', command], ['--unknown', command, '--format=json']].each do |args|
        stdout, _stderr, status = run_cli(*args)

        expect(JSON.parse(stdout).fetch('errors').first.fetch('class')).to eq('OptionParser::InvalidOption')
        expect(status.exitstatus).to eq(1)
      end
    end
  end

  it 'preserves ordinary help and automatic parser commands on valid invocations' do
    stdout, _stderr, status = run_cli('--help')
    expect(stdout).to include('Usage:', '--format=FORMAT')
    expect(status.exitstatus).to eq(0)

    stdout, _stderr, status = run_cli('--*-completion-bash=--')
    expect(stdout).to include('--format=')
    expect(status.exitstatus).to eq(0)

    stdout, stderr, status = run_cli('--version')
    expect(stdout).to eq('')
    expect(stderr).to include('version unknown')
    expect(status.exitstatus).to eq(1)
  end

  it 'does not treat positional arguments after -- as a JSON format request' do
    stdout, _stderr, status = run_cli('--unknown', '--', '--format=json')

    expect(stdout).to eq('')
    expect(status.exitstatus).to eq(1)
  end

  it 'rejects JSON for modification modes with a structured error' do
    %w[--autofix --generate-todo].each do |mode|
      stdout, _stderr, status = run_cli('--format=json', mode)

      expect(JSON.parse(stdout).fetch('errors').first.fetch('message')).to include('audit')
      expect(status.exitstatus).to eq(1)
    end
  end
end
