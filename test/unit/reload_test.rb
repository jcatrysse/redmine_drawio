# frozen_string_literal: true

require File.expand_path('../test_helper', __dir__)
require 'open3'

# Development reloads the application on a changed file. The test environment cannot,
# so a process of its own does it, with this plugin as the only one.
class DrawioReloadTest < ActiveSupport::TestCase
  SCRIPT = <<-'RUBY'
    require 'tmpdir'
    require './config/application'
    Dir.mktmpdir do |plugins|
      ARGV.each { |plugin| FileUtils.cp_r(plugin, File.join(plugins, File.basename(plugin))) }
      Rails.application.config.redmine_plugins_directory = plugins
      Rails.application.class.initializer(:reload_in_test, after: :load_environment_config) do |app|
        app.config.enable_reloading = true
      end
      Rails.application.initialize!

      patched = %w[UserPreference ApplicationController Redmine::WikiFormatting::CommonMark::Helper
                   Redmine::WikiFormatting::Textile::Helper]
      state = lambda do
        patched.map { |name| [name, name.constantize.ancestors.map(&:to_s).grep(/RedmineDrawio/).sort] } +
          [Redmine::Hook.listeners.map { |l| l.class.name }.grep(/RedmineDrawio/).sort,
           Redmine::WikiFormatting::Macros.available_macros.keys.grep(/drawio/).sort]
      end
      started = state.call
      abort "not patched: #{started}" if started.first.last.empty?
      3.times do |i|
        Rails.application.reloader.reload!
        abort "reload #{i + 1}: #{state.call - started} instead of #{started - state.call}" unless state.call == started
      end
      puts 'reloaded'
    end
  RUBY

  def test_a_reload_leaves_the_plugin_as_it_was_after_the_start
    output, status = Open3.capture2e({ 'RUBYOPT' => '-W0' }, RbConfig.ruby, '-', File.expand_path('../..', __dir__),
                                     stdin_data: SCRIPT, chdir: Rails.root.to_s)
    assert status.success? && output.end_with?("reloaded\n"), output.lines.first(12).join
  end
end
