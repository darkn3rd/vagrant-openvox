# frozen_string_literal: true

require_relative "installer_options"

module VagrantPlugins
  module OpenVox
    module Config
      # Configuration for the standalone `openvox_install` provisioner.
      class OpenVoxInstall < Vagrant.plugin("2", :config)
        include InstallerOptions

        # The directory holding the puppet binary, if not /opt/puppetlabs/bin.
        attr_accessor :binary_path

        def initialize
          super
          @binary_path = UNSET_VALUE
          initialize_installer_options
        end

        def finalize!
          super
          @binary_path = nil if @binary_path == UNSET_VALUE
          finalize_installer_options!
        end

        def validate(_machine)
          errors = _detected_errors
          validate_installer_options(errors)
          { "openvox_install provisioner" => errors }
        end
      end
    end
  end
end
