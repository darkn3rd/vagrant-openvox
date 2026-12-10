# frozen_string_literal: true

module VagrantPlugins
  module OpenVox
    module Errors
      class OpenVoxError < Vagrant::Errors::VagrantError
        error_namespace("vagrant_openvox.errors")
      end

      class BinaryNotFound < OpenVoxError
        error_key(:binary_not_found)
      end

      class MissingSharedFolders < OpenVoxError
        error_key(:missing_shared_folders)
      end

      class InstallFailed < OpenVoxError
        error_key(:install_failed)
      end

      class UnsupportedGuest < OpenVoxError
        error_key(:unsupported_guest)
      end
    end
  end
end
