# frozen_string_literal: true

require_relative "installer_options"

module VagrantPlugins
  module OpenVox
    module Config
      # Configuration for the `openvox_apply` provisioner. The options match
      # Vagrant's built-in `puppet` provisioner, plus the installer options.
      class OpenVoxApply < Vagrant.plugin("2", :config)
        include InstallerOptions

        # The path to the directory holding the puppet binary.
        attr_accessor :binary_path
        attr_accessor :facter
        attr_accessor :structured_facts
        attr_accessor :hiera_config_path
        attr_accessor :manifest_file
        attr_accessor :manifests_path
        attr_accessor :environment
        attr_accessor :environment_path
        attr_accessor :environment_variables
        attr_accessor :module_path
        attr_accessor :options
        attr_accessor :synced_folder_type
        attr_accessor :synced_folder_args
        attr_accessor :temp_dir
        attr_accessor :working_directory

        def initialize
          super

          @binary_path           = UNSET_VALUE
          @hiera_config_path     = UNSET_VALUE
          @manifest_file         = UNSET_VALUE
          @manifests_path        = UNSET_VALUE
          @environment           = UNSET_VALUE
          @environment_path      = UNSET_VALUE
          @environment_variables = UNSET_VALUE
          @module_path           = UNSET_VALUE
          @options               = []
          @facter                = {}
          @synced_folder_type    = UNSET_VALUE
          @synced_folder_args    = UNSET_VALUE
          @temp_dir              = UNSET_VALUE
          @working_directory     = UNSET_VALUE
          @structured_facts      = UNSET_VALUE
          initialize_installer_options
        end

        def merge(other)
          super.tap do |result|
            result.facter = @facter.merge(other.facter)
          end
        end

        def finalize!
          super

          if @environment_path == UNSET_VALUE && @manifests_path == UNSET_VALUE
            # Neither is set: use the manifests directory next to the Vagrantfile.
            @manifests_path = [:host, "manifests"]
          end

          # Plain strings are paths on the host.
          if @environment_path != UNSET_VALUE && !@environment_path.is_a?(Array)
            @environment_path = [:host, @environment_path]
          end
          if @manifests_path != UNSET_VALUE && !@manifests_path.is_a?(Array)
            @manifests_path = [:host, @manifests_path]
          end
          @hiera_config_path = nil if @hiera_config_path == UNSET_VALUE

          if @environment_path == UNSET_VALUE
            @manifests_path[0] = @manifests_path[0].to_sym
            @environment_path  = nil
            @manifest_file     = "default.pp" if @manifest_file == UNSET_VALUE
            @environment       = "" if @environment == UNSET_VALUE
          else
            @environment_path[0] = @environment_path[0].to_sym
            @environment    = "production" if @environment == UNSET_VALUE
            @manifests_path = nil if @manifests_path == UNSET_VALUE
            @manifest_file  = nil if @manifest_file == UNSET_VALUE
          end

          @environment_variables = {} if @environment_variables == UNSET_VALUE

          @binary_path        = nil if @binary_path == UNSET_VALUE
          @module_path        = nil if @module_path == UNSET_VALUE
          @synced_folder_type = nil if @synced_folder_type == UNSET_VALUE
          @synced_folder_args = nil if @synced_folder_args == UNSET_VALUE
          @temp_dir           = "/tmp/vagrant-openvox" if @temp_dir == UNSET_VALUE
          @working_directory  = nil if @working_directory == UNSET_VALUE
          @structured_facts   = nil if @structured_facts == UNSET_VALUE

          finalize_installer_options!
        end

        # The module paths, expanded relative to the root path.
        def expanded_module_paths(root_path)
          return [] unless module_path

          Array(module_path).map do |path|
            Pathname.new(path).expand_path(root_path)
          end
        end

        def validate(machine)
          errors = _detected_errors
          root   = machine.env.root_path

          if manifests_path && manifests_path[0].to_sym == :host
            expanded_path = Pathname.new(manifests_path[1]).expand_path(root)
            if !expanded_path.directory?
              errors << I18n.t("vagrant_openvox.config.manifests_path_missing",
                               path: expanded_path.to_s)
            elsif manifest_file
              expanded_manifest_file = expanded_path.join(manifest_file)
              if !expanded_manifest_file.file? && !expanded_manifest_file.directory?
                errors << I18n.t("vagrant_openvox.config.manifest_missing",
                                 manifest: expanded_manifest_file.to_s)
              end
            end
          elsif environment_path && environment_path[0].to_sym == :host
            expanded_path = Pathname.new(environment_path[1]).expand_path(root)
            if !expanded_path.directory?
              errors << I18n.t("vagrant_openvox.config.environment_path_missing",
                               path: expanded_path.to_s)
            else
              env_dir = expanded_path.join(environment)
              if !env_dir.file? && !env_dir.directory?
                errors << I18n.t("vagrant_openvox.config.environment_missing",
                                 environment: environment.to_s,
                                 environmentpath: expanded_path.to_s)
              end
            end
          end

          if environment_path.nil? && manifests_path.nil?
            errors << I18n.t("vagrant_openvox.config.no_manifest_or_environment")
          end

          expanded_module_paths(root).each do |path|
            unless path.directory?
              errors << I18n.t("vagrant_openvox.config.module_path_missing", path: path)
            end
          end

          validate_installer_options(errors)

          { "openvox_apply provisioner" => errors }
        end
      end
    end
  end
end
