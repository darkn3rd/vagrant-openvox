# frozen_string_literal: true

require_relative "../installer"

module VagrantPlugins
  module OpenVox
    module Provisioner
      # Installs OpenVox and does nothing else. Useful before a shell
      # provisioner, or to set up an OpenVox server.
      class OpenVoxInstall < Vagrant.plugin("2", :provisioner)
        def provision
          Installer.new(@machine, @config).ensure_installed!
        end
      end
    end
  end
end
