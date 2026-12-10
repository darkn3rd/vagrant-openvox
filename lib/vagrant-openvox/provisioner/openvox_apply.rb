# frozen_string_literal: true

require "digest/md5"
require "log4r"
require "tempfile"
require "yaml"
require_relative "../errors"
require_relative "../installer"

module VagrantPlugins
  module OpenVox
    module Provisioner
      # Runs `puppet apply` on the guest, like Vagrant's built-in `puppet`
      # provisioner, after making sure OpenVox is installed.
      class OpenVoxApply < Vagrant.plugin("2", :provisioner)
        def initialize(machine, config)
          super
          @logger = Log4r::Logger.new("vagrant::provisioners::openvox_apply")
        end

        def configure(root_config)
          root_path = @machine.env.root_path
          @expanded_module_paths = @config.expanded_module_paths(root_path)

          @module_paths = @expanded_module_paths.map do |path|
            key = Digest::MD5.hexdigest(path.to_s)
            [path, File.join(config.temp_dir, "modules-#{key}")]
          end

          folder_opts = {}
          folder_opts[:type]  = @config.synced_folder_type if @config.synced_folder_type
          folder_opts[:owner] = "root" unless @config.synced_folder_type
          folder_opts[:args]  = @config.synced_folder_args if @config.synced_folder_args
          folder_opts[:nfs__quiet] = true

          if @config.environment_path.is_a?(Array) && @config.environment_path[0].to_sym == :host
            root_config.vm.synced_folder(
              File.expand_path(@config.environment_path[1], root_path),
              environments_guest_path, folder_opts
            )
          end

          if @config.manifest_file
            @manifest_file = File.join(manifests_guest_path, @config.manifest_file)
            if @config.manifests_path[0].to_sym == :host
              root_config.vm.synced_folder(
                File.expand_path(@config.manifests_path[1], root_path),
                manifests_guest_path, folder_opts
              )
            end
          end

          @module_paths.each do |from, to|
            root_config.vm.synced_folder(from, to, folder_opts)
          end
        end

        def provision
          # Wait for a pending reboot when the guest can tell us (Windows).
          if @machine.guest.capability?(:wait_for_reboot)
            @machine.guest.capability(:wait_for_reboot)
          end

          Installer.new(@machine, @config).ensure_installed!

          # In environment mode puppet apply still needs a manifest; take it
          # from environment.conf when one is set there.
          unless @manifest_file
            @manifest_file = "#{environments_guest_path}/#{@config.environment}/manifests"
            parse_environment_metadata
          end

          check = []
          if @config.manifests_path.is_a?(Array) && @config.manifests_path[0] == :host
            check << manifests_guest_path
          end
          if @config.environment_path.is_a?(Array) && @config.environment_path[0] == :host
            check << environments_guest_path
          end
          @module_paths.each { |_, guest_path| check << guest_path }

          if windows?
            @machine.communicate.sudo("mkdir -p #{config.temp_dir}", shell: :powershell)
          else
            @machine.communicate.sudo("mkdir -p #{config.temp_dir}; chmod 0777 #{config.temp_dir}")
          end

          verify_shared_folders(check)
          verify_binary("puppet")
          upload_hiera_config
          upload_structured_facts
          run_puppet_apply
        end

        def parse_environment_metadata
          environment_conf = File.join(environments_guest_path, @config.environment, "environment.conf")
          return unless @machine.communicate.test("test -e #{environment_conf}", sudo: true)

          @machine.communicate.sudo("cat #{environment_conf}") do |type, data|
            next unless type == :stdout

            data.each_line do |line|
              next unless line =~ /^\s*manifest\s*=\s*([^\s]+)/

              manifest = Regexp.last_match(1).dup
              manifest.gsub!("$codedir", File.dirname(environments_guest_path))
              manifest.gsub!("$environment", @config.environment)
              unless manifest.start_with?("/")
                manifest = File.join(environments_guest_path, @config.environment, manifest)
              end
              @manifest_file = manifest
              @logger.debug("Using manifest from environment.conf: #{@manifest_file}")
            end
          end
        end

        def manifests_guest_path
          if config.manifests_path[0] == :host
            key = Digest::MD5.hexdigest(config.manifests_path[1])
            File.join(config.temp_dir, "manifests-#{key}")
          else
            config.manifests_path[1]
          end
        end

        def environments_guest_path
          if config.environment_path[0] == :host
            File.join(config.temp_dir, "environments")
          else
            config.environment_path[1]
          end
        end

        def verify_binary(binary)
          if windows?
            test_cmd = "where.exe #{binary}"
            test_cmd = "where.exe \"#{@config.binary_path}:#{binary}\"" if @config.binary_path
            return if @machine.communicate.test(test_cmd)
          elsif @config.binary_path
            return if @machine.communicate.test(
              "test -x #{File.join(@config.binary_path, binary)}", sudo: true
            )
          elsif @machine.communicate.test("sh -c 'command -v #{binary}'", sudo: true)
            return
          end

          @config.binary_path = Installer::DEFAULT_BIN_DIR
          return if @machine.communicate.test("test -x #{Installer::DEFAULT_BIN_DIR}/#{binary}", sudo: true)

          raise Errors::BinaryNotFound, binary: binary
        end

        def upload_hiera_config
          @hiera_config_path = nil
          return unless config.hiera_config_path

          local_hiera_path   = File.expand_path(config.hiera_config_path, @machine.env.root_path)
          @hiera_config_path = File.join(config.temp_dir, "hiera.yaml")
          @machine.communicate.upload(local_hiera_path, @hiera_config_path)
        end

        # With structured_facts on, config.facter is written as a YAML
        # external fact file instead of FACTER_ variables.
        def upload_structured_facts
          return unless config.structured_facts && !config.facter.empty?

          facts_dir = windows? ? "/ProgramData/PuppetLabs/facter/facts.d" : "/etc/puppetlabs/facter/facts.d"
          remote    = File.join(config.temp_dir, "vagrant_facts.yaml")

          Tempfile.create("vagrant_facts.yaml") do |t|
            t.write(config.facter.to_yaml)
            t.close
            @machine.communicate.upload(t.path, remote)
          end

          if windows?
            @machine.communicate.sudo(
              "New-Item -ItemType Directory -Force -Path #{facts_dir} | Out-Null; " \
              "Copy-Item #{remote} #{facts_dir}/vagrant_facts.yaml",
              shell: :powershell
            )
          else
            @machine.communicate.sudo("mkdir -p #{facts_dir} && cp #{remote} #{facts_dir}/vagrant_facts.yaml")
          end
        end

        def build_command
          default_module_path = windows? ? "/ProgramData/PuppetLabs/puppet/etc/modules" : "/etc/puppetlabs/code/modules"

          options = [config.options].flatten
          module_paths = @module_paths.map { |_, to| to }
          unless @module_paths.empty?
            module_paths << default_module_path
            options << "--modulepath '#{module_paths.join(windows? ? ";" : ":")}'"
          end

          options << "--hiera_config=#{@hiera_config_path}" if @hiera_config_path
          options << "--color=false" unless @machine.env.ui.color?
          options << "--detailed-exitcodes"
          if config.environment_path
            options << "--environmentpath #{environments_guest_path}/"
            options << "--environment #{@config.environment}"
          end
          options << @manifest_file

          facter = nil
          if !config.structured_facts && !config.facter.empty?
            facts = config.facter.map { |key, value| "FACTER_#{key}='#{value}'" }
            facts.map! { |v| "$env:#{v};" } if windows?
            facter = facts.join(" ")
          end

          puppet_bin = "puppet"
          puppet_bin = File.join(@config.binary_path, puppet_bin) if @config.binary_path

          env_vars = nil
          unless config.environment_variables.nil? || config.environment_variables.empty?
            env_vars = config.environment_variables.map { |k, v| "#{k}=\"#{v}\"" }
            env_vars = if windows?
                         env_vars.map { |e| "$env:#{e}" }.join("; ") + ";"
                       else
                         env_vars.join(" ")
                       end
          end

          command = [env_vars, facter, puppet_bin, "apply", options.join(" ")]
                    .compact.map(&:to_s).join(" ")

          if config.working_directory
            command = if windows?
                        "cd #{config.working_directory}; if ($?) { #{command} }"
                      else
                        "cd #{config.working_directory} && #{command}"
                      end
          end

          command
        end

        def run_puppet_apply
          command = build_command

          if config.environment_path
            @machine.ui.info(I18n.t("vagrant_openvox.apply.running_env",
                                    environment: config.environment))
          else
            @machine.ui.info(I18n.t("vagrant_openvox.apply.running",
                                    manifest: config.manifest_file))
          end

          opts = {
            elevated: true,
            error_class: Vagrant::Errors::VagrantError,
            error_key: :ssh_bad_exit_status_muted,
            good_exit: [0, 2],
          }
          opts[:shell] = :powershell if windows?

          @machine.communicate.sudo(command, opts) do |_type, data|
            @machine.ui.info(data.chomp) unless data.chomp.empty?
          end
        end

        def verify_shared_folders(folders)
          folders.each do |folder|
            @logger.debug("Checking for shared folder: #{folder}")
            ok = if windows?
                   @machine.communicate.test("Test-Path #{folder}", shell: :powershell)
                 else
                   @machine.communicate.test("test -d #{folder}", sudo: true)
                 end
            raise Errors::MissingSharedFolders unless ok
          end
        end

        def windows?
          %i[winrm winssh].include?(@machine.config.vm.communicator)
        end
      end
    end
  end
end
