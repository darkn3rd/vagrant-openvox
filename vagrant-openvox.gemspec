# frozen_string_literal: true

require_relative "lib/vagrant-openvox/version"

Gem::Specification.new do |spec|
  spec.name        = "vagrant-openvox"
  spec.version     = VagrantPlugins::OpenVox::VERSION
  spec.authors     = ["Joaquin Menchaca"]
  spec.license     = "MIT"
  spec.summary     = "Vagrant provisioners for OpenVox (puppet apply and puppet agent) with automatic install"
  spec.description = <<~DESC
    Provisions Vagrant machines with OpenVox, the community fork of Puppet.
    Offers openvox_apply and openvox_agent provisioners that mirror Vagrant's
    built-in puppet and puppet_server provisioners, and installs OpenVox on
    the guest from the Vox Pupuli package repositories when it is missing.
  DESC
  spec.homepage = "https://github.com/darkn3rd/vagrant-openvox"
  spec.metadata = {
    "source_code_uri" => spec.homepage,
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "changelog_uri"   => "#{spec.homepage}/blob/main/CHANGELOG.md",
  }

  spec.required_ruby_version = ">= 3.0"
  spec.files = Dir["lib/**/*", "locales/**/*", "README.md", "CHANGELOG.md", "LICENSE"]
  spec.require_paths = ["lib"]
end
