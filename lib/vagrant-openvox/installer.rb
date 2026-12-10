# frozen_string_literal: true

require "shellwords"
require_relative "errors"

module VagrantPlugins
  module OpenVox
    # Puts OpenVox on a guest by uploading and running install_openvox.sh.
    #
    # With `install = true` it installs only when the puppet binary is missing,
    # when a pinned `version` differs from the installed one, or when one of
    # the `extra_packages` is missing. `install = :force` always runs the
    # installer, and `install = false` never does.
    class Installer
      DEFAULT_BIN_DIR = "/opt/puppetlabs/bin"
      REMOTE_SCRIPT   = "/tmp/vagrant-openvox-install.sh"

      def initialize(machine, config)
        @machine = machine
        @config  = config
        @logger  = Log4r::Logger.new("vagrant::openvox::installer")
      end

      def ensure_installed!
        return if @config.install == false

        if windows?
          @machine.ui.warn(I18n.t("vagrant_openvox.installer.windows_skipped"))
          return
        end

        if @config.install != :force
          current = installed_version
          if current && version_satisfied?(current) && extra_packages_installed?
            @machine.ui.info(I18n.t("vagrant_openvox.installer.already_installed",
                                    version: current))
            return
          end
        end

        run_installer
      end

      # The version reported by `puppet --version` on the guest, or nil.
      def installed_version
        bin = File.join(@config.binary_path || DEFAULT_BIN_DIR, "puppet")
        return nil unless @machine.communicate.test("test -x #{bin}", sudo: true)

        out = +""
        @machine.communicate.sudo("#{bin} --version", error_check: false) do |type, data|
          out << data if type == :stdout
        end
        out.lines.map(&:strip).reject(&:empty?).last
      end

      def version_satisfied?(current)
        @config.version == :latest || current == @config.version
      end

      def extra_packages_installed?
        @config.extra_packages.all? do |pkg|
          q = Shellwords.escape(pkg)
          @machine.communicate.test(
            "rpm -q #{q} >/dev/null 2>&1 || " \
            "dpkg-query -W -f='${Status}' #{q} 2>/dev/null | grep -q 'install ok installed'",
            sudo: true
          )
        end
      end

      # The arguments passed to install_openvox.sh.
      def script_args
        args = ["-c", @config.collection, "-v", @config.version.to_s]
        args += ["-p", @config.extra_packages.join(" ")] unless @config.extra_packages.empty?
        args += ["-P", @config.platform] if @config.platform
        args += ["-u", @config.release_package_url] if @config.release_package_url
        args
      end

      def run_installer
        @machine.ui.info(I18n.t("vagrant_openvox.installer.installing",
                                collection: @config.collection,
                                version: @config.version.to_s))

        comm = @machine.communicate
        comm.upload(OpenVox.install_script_path.to_s, REMOTE_SCRIPT)

        command = "sh #{REMOTE_SCRIPT} #{Shellwords.join(script_args)}"
        @logger.debug("Running installer: #{command}")

        output = +""
        status = comm.sudo(command, error_check: false) do |_type, data|
          output << data
          line = data.chomp
          @machine.ui.detail(line) unless line.empty?
        end
        comm.sudo("rm -f #{REMOTE_SCRIPT}", error_check: false)

        return if status.to_i.zero?

        raise Errors::InstallFailed,
              status: status,
              output: output.lines.last(20).join
      end

      private

      def windows?
        %i[winrm winssh].include?(@machine.config.vm.communicator)
      end
    end
  end
end
