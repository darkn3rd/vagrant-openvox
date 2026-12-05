# frozen_string_literal: true

module VagrantPlugins
  module OpenVox
    module Config
      # Options shared by every provisioner in this plugin that control how
      # OpenVox gets onto the guest before it runs.
      module InstallerOptions
        DEFAULT_COLLECTION = "openvox8"
        VERSION_FORMAT     = /\A\d+\.\d+\.\d+\z/.freeze
        COLLECTION_FORMAT  = /\Aopenvox\d+\z/.freeze

        def self.included(base)
          # install:             true (install when missing), false, or :force
          # version:             :latest or an exact openvox-agent version, "8.23.1"
          # collection:          "openvox7", "openvox8", "openvox9"
          # extra_packages:      more packages from the collection, ["openvox-server"]
          # platform:            repository platform to use instead of detecting it
          # release_package_url: full URL of the release package to use
          base.send(:attr_accessor, :install, :version, :collection,
                    :extra_packages, :platform, :release_package_url)
        end

        def initialize_installer_options
          @install             = Vagrant::Plugin::V2::Config::UNSET_VALUE
          @version             = Vagrant::Plugin::V2::Config::UNSET_VALUE
          @collection          = Vagrant::Plugin::V2::Config::UNSET_VALUE
          @extra_packages      = Vagrant::Plugin::V2::Config::UNSET_VALUE
          @platform            = Vagrant::Plugin::V2::Config::UNSET_VALUE
          @release_package_url = Vagrant::Plugin::V2::Config::UNSET_VALUE
        end

        def finalize_installer_options!
          unset = Vagrant::Plugin::V2::Config::UNSET_VALUE

          @install = true if @install == unset
          @install = :force if @install.to_s == "force"

          if @version == unset || @version.nil? || @version.to_s == "latest"
            @version = :latest
          else
            @version = @version.to_s
          end

          if @collection == unset || @collection.nil?
            @collection = if @version == :latest || @version !~ VERSION_FORMAT
                            DEFAULT_COLLECTION
                          else
                            "openvox#{@version.split(".").first}"
                          end
          end
          @collection = @collection.to_s

          @extra_packages      = [] if @extra_packages == unset || @extra_packages.nil?
          @extra_packages      = Array(@extra_packages).map(&:to_s)
          @platform            = nil if @platform == unset
          @release_package_url = nil if @release_package_url == unset
        end

        def validate_installer_options(errors)
          unless [true, false, :force].include?(@install)
            errors << I18n.t("vagrant_openvox.config.invalid_install", value: @install.inspect)
          end

          if @version != :latest && @version !~ VERSION_FORMAT
            errors << I18n.t("vagrant_openvox.config.invalid_version", value: @version)
          end

          if @collection !~ COLLECTION_FORMAT
            errors << I18n.t("vagrant_openvox.config.invalid_collection", value: @collection)
          elsif @version != :latest && @version =~ VERSION_FORMAT &&
                @collection != "openvox#{@version.split(".").first}"
            errors << I18n.t("vagrant_openvox.config.version_collection_mismatch",
                             version: @version, collection: @collection)
          end

          errors
        end
      end
    end
  end
end
