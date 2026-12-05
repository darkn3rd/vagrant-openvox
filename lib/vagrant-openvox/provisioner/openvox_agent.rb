# frozen_string_literal: true

require "log4r"
require "shellwords"
require_relative "../errors"
require_relative "../installer"

module VagrantPlugins
  module OpenVox
    module Provisioner
      # Runs `puppet agent --onetime` against an OpenVox server, like
      # Vagrant's built-in `puppet_server` provisioner, after making sure
      # OpenVox is installed.
      class OpenVoxAgent < Vagrant.plugin("2", :provisioner)
        def initialize(machine, config)
          super
          @logger = Log4r::Logger.new("vagrant::provisioners::openvox_agent")
        end

        def provision
          if @machine.config.vm.communicator == :winrm
            raise Vagrant::Errors::ProvisionerWinRMUnsupported, name: "openvox_agent"
          end

          Installer.new(@machine, @config).ensure_installed!
          verify_binary("puppet")
          run_puppet_agent
        end

        # Finds puppet in the configured binary_path, then in root's PATH,
        # then in /opt/puppetlabs/bin, where the packages put it but which
        # sudo's secure_path often leaves out.
        def verify_binary(binary)
          comm = @machine.communicate
          if @config.binary_path
            return if comm.test("test -x #{File.join(@config.binary_path, binary)}", sudo: true)
          elsif comm.test("sh -c 'command -v #{binary}'", sudo: true)
            return
          end

          @config.binary_path = Installer::DEFAULT_BIN_DIR
          return if comm.test("test -x #{Installer::DEFAULT_BIN_DIR}/#{binary}", sudo: true)

          raise Errors::BinaryNotFound, binary: binary
        end

        # The certname: puppet_node when set; otherwise none when the VM has
        # a hostname (so the hostname is used); otherwise the box name.
        def certname
          return config.puppet_node if config.puppet_node
          return nil if @machine.config.vm.hostname

          @machine.config.vm.box
        end

        def build_command(cert_options = [])
          options = [config.options].flatten.compact.map(&:to_s)
          cn = certname
          options += ["--certname", cn] if cn
          options += cert_options
          options << "--color=false" unless @machine.env.ui.color?

          facter = config.facter.map { |key, value| "FACTER_#{key}='#{value}'" }

          puppet_bin = "puppet"
          puppet_bin = File.join(@config.binary_path, puppet_bin) if @config.binary_path

          [
            *facter,
            puppet_bin, "agent", "--onetime", "--no-daemonize",
            *options,
            "--server", config.puppet_server,
            "--detailed-exitcodes", "|| [ $? -eq 2 ]",
          ].join(" ")
        end

        def run_puppet_agent
          comm = @machine.communicate
          cert_options = []

          if config.client_cert_path && config.client_private_key_path
            @machine.ui.info(I18n.t("vagrant_openvox.agent.uploading_client_cert"))
            cn      = certname
            dirname = "/tmp/openvox-#{Time.now.to_i}-#{rand(1000)}"
            comm.sudo("mkdir -p #{dirname}/certs #{dirname}/private_keys")
            comm.sudo("chmod -R 0777 #{dirname}")
            root = @machine.env.root_path
            comm.upload(File.expand_path(config.client_cert_path, root),
                        "#{dirname}/certs/#{cn}.pem")
            comm.upload(File.expand_path(config.client_private_key_path, root),
                        "#{dirname}/private_keys/#{cn}.pem")
            cert_options << "--certdir=#{dirname}/certs"
            cert_options << "--privatekeydir=#{dirname}/private_keys"
          end

          command = build_command(cert_options)
          @machine.ui.info(I18n.t("vagrant_openvox.agent.running", server: config.puppet_server))
          comm.sudo(command) do |_type, data|
            @machine.ui.info(data.chomp) unless data.chomp.empty?
          end
        end
      end
    end
  end
end
