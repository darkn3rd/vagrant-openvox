# frozen_string_literal: true

require "pathname"

begin
  require "vagrant"
rescue LoadError
  raise "The vagrant-openvox plugin must be run within Vagrant."
end

require "vagrant-openvox/version"
require "vagrant-openvox/plugin"

module VagrantPlugins
  module OpenVox
    # Root of the gem, used to find locales and the installer script.
    def self.source_root
      @source_root ||= Pathname.new(File.expand_path("..", __dir__))
    end

    def self.install_script_path
      source_root.join("lib", "vagrant-openvox", "scripts", "install_openvox.sh")
    end
  end
end
