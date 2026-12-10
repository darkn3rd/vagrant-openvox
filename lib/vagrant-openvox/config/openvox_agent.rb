# frozen_string_literal: true

require_relative "installer_options"

module VagrantPlugins
  module OpenVox
    module Config
      # Configuration for the `openvox_agent` provisioner. The options match
      # Vagrant's built-in `puppet_server` provisioner, plus the installer
      # options. `server` and `node` are shorter aliases of `puppet_server`
      # and `puppet_node`.
      class OpenVoxAgent < Vagrant.plugin("2", :config)
        include InstallerOptions

        # The path to the directory holding the puppet binary.
        attr_accessor :binary_path
        attr_accessor :client_cert_path
        attr_accessor :client_private_key_path
        attr_accessor :facter
        attr_accessor :options
        attr_accessor :puppet_server
        attr_accessor :puppet_node

        alias server puppet_server
        alias server= puppet_server=
        alias node puppet_node
        alias node= puppet_node=

        def initialize
          super

          @binary_path             = UNSET_VALUE
          @client_cert_path        = UNSET_VALUE
          @client_private_key_path = UNSET_VALUE
          @facter                  = {}
          @options                 = []
          @puppet_node             = UNSET_VALUE
          @puppet_server           = UNSET_VALUE
          initialize_installer_options
        end

        def merge(other)
          super.tap do |result|
            result.facter = @facter.merge(other.facter)
          end
        end

        def finalize!
          super

          @binary_path             = nil if @binary_path == UNSET_VALUE
          @client_cert_path        = nil if @client_cert_path == UNSET_VALUE
          @client_private_key_path = nil if @client_private_key_path == UNSET_VALUE
          @puppet_node             = nil if @puppet_node == UNSET_VALUE
          @puppet_server           = "puppet" if @puppet_server == UNSET_VALUE

          finalize_installer_options!
        end

        def validate(machine)
          errors = _detected_errors
          root   = machine.env.root_path

          if (client_cert_path && !client_private_key_path) ||
             (client_private_key_path && !client_cert_path)
            errors << I18n.t("vagrant_openvox.config.client_cert_and_private_key")
          end

          if client_cert_path && !Pathname.new(client_cert_path).expand_path(root).file?
            errors << I18n.t("vagrant_openvox.config.client_cert_not_found")
          end

          if client_private_key_path &&
             !Pathname.new(client_private_key_path).expand_path(root).file?
            errors << I18n.t("vagrant_openvox.config.client_private_key_not_found")
          end

          if !puppet_node && (client_cert_path || client_private_key_path)
            errors << I18n.t("vagrant_openvox.config.cert_requires_node")
          end

          validate_installer_options(errors)

          { "openvox_agent provisioner" => errors }
        end
      end
    end
  end
end
