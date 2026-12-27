# frozen_string_literal: true

require 'bundler'
require 'open3'
require 'rubygems/package'
require 'tmpdir'
require 'yaml'

RSpec.describe 'The gem' do
  let(:root) { File.expand_path('..', __dir__) }
  let(:spec) { Gem::Specification.load("#{root}/permit-sdk.gemspec") }

  # Runs a command without the gems of this bundle.
  def run(*command, **env)
    output, status = Bundler.with_unbundled_env do
      Open3.capture2e(env.transform_keys(&:to_s), *command)
    end
    raise "#{command.join(' ')}: #{output}" unless status.success?

    output
  end

  it 'has the code, its types and three texts, and nothing else' do
    tracked = run('git', '-C', root, 'ls-files', 'lib', 'sig', 'CHANGELOG.md', 'LICENSE',
                  'README.md').split("\n")

    expect(spec.files).to match_array(tracked)
    expect(tracked.grep_v(%r{\Alib/.*\.rb\z|\Asig/.*\.rbs\z}))
      .to eq(%w[CHANGELOG.md LICENSE README.md sig/manifest.yaml])
  end

  it 'needs only json, in the versions that the specs run with' do
    expect(spec.runtime_dependencies).to eq([Gem::Dependency.new('json', '>= 2.21.2', '< 4')])
  end

  it 'goes only to RubyGems, and only from an owner with a second factor' do
    expect(spec.metadata).to include('allowed_push_host' => 'https://rubygems.org',
                                     'rubygems_mfa_required' => 'true')
  end

  it 'has notes about its version in the changelog' do
    final = spec.version.release

    expect(File.read("#{root}/CHANGELOG.md")).to match(/^## #{Regexp.escape(final.to_s)}\n+\S/)
  end

  # An application often checks its types with an older rbs than the one of this bundle. Every Ruby
  # comes with one.
  it 'has types that the oldest installed rbs can read' do
    code = 'versions = Gem::Specification.find_all_by_name("rbs").map(&:version); ' \
           'load Gem.activate_bin_path("rbs", "rbs", versions.min.to_s)'
    libraries = YAML.load_file("#{root}/sig/manifest.yaml")['dependencies']
    options = libraries.flat_map { |library| ['-r', library['name']] }

    expect { run(RbConfig.ruby, '-e', code, '--', '-I', "#{root}/sig", *options, 'validate') }
      .not_to raise_error
  end

  it 'works after an installation in an empty folder' do
    Dir.mktmpdir do |given|
      folder = File.realpath(given)
      file = "#{folder}/permit-sdk.gem"
      Dir.chdir(root) { run('gem', 'build', '--strict', '--output', file, 'permit-sdk.gemspec') }
      json = Gem.loaded_specs.fetch('json').base_dir
      gems = { GEM_HOME: folder, GEM_PATH: [folder, json].join(File::PATH_SEPARATOR) }
      run('gem', 'install', '--local', '--ignore-dependencies', '--no-document', file, **gems)

      expect(run(RbConfig.ruby, "#{root}/.github/scripts/check_example.rb", **gems))
        .to start_with("#{folder}/gems/permit-sdk-#{spec.version} works")
    end
  end
end
