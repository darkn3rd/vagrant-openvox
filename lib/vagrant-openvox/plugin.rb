# frozen_string_literal: true

module VagrantPlugins
  module OpenVox
    class Plugin < Vagrant.plugin("2")
      name "openvox"
      description <<-DESC
      Provisions machines with OpenVox, the community fork of Puppet, using
      `puppet apply` or `puppet agent`, and installs OpenVox on the guest
      first when it is missing.
      DESC

      def self.setup_i18n
        I18n.load_path.concat(Dir.glob(File.expand_path("../../locales/*.yml", __dir__)))
        I18n.reload!
      end

      setup_i18n

      config(:openvox_install, :provisioner) do
        require_relative "config/openvox_install"
        Config::OpenVoxInstall
      end

      config(:openvox_apply, :provisioner) do
        require_relative "config/openvox_apply"
        Config::OpenVoxApply
      end

      config(:openvox_agent, :provisioner) do
        require_relative "config/openvox_agent"
        Config::OpenVoxAgent
      end

      provisioner(:openvox_install) do
        require_relative "provisioner/openvox_install"
        Provisioner::OpenVoxInstall
      end

      provisioner(:openvox_apply) do
        require_relative "provisioner/openvox_apply"
        Provisioner::OpenVoxApply
      end

      provisioner(:openvox_agent) do
        require_relative "provisioner/openvox_agent"
        Provisioner::OpenVoxAgent
      end
    end
  end
end
