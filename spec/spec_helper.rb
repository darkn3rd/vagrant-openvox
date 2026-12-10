# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))
require "vagrant-openvox"
require "vagrant-openvox/config/openvox_apply"
require "vagrant-openvox/config/openvox_agent"
require "vagrant-openvox/config/openvox_install"
require "vagrant-openvox/provisioner/openvox_apply"
require "vagrant-openvox/provisioner/openvox_agent"
require "vagrant-openvox/provisioner/openvox_install"
require "tmpdir"

module SpecHelpers
  # A stand-in for a Vagrant machine: records commands and answers `test`
  # calls from a hash of command => result.
  class FakeCommunicator
    attr_reader :sudo_commands, :uploads
    attr_accessor :test_results, :stdout_for, :exit_for

    def initialize
      @sudo_commands = []
      @uploads       = []
      @test_results  = {}
      @stdout_for    = {}
      @exit_for      = {}
    end

    def test(command, _opts = {})
      @test_results.fetch(command, false)
    end

    def sudo(command, _opts = {})
      @sudo_commands << command
      out = @stdout_for.find { |k, _| command.include?(k) }&.last
      yield(:stdout, out) if out && block_given?
      @exit_for.find { |k, _| command.include?(k) }&.last || 0
    end

    def upload(from, to)
      @uploads << [from, to]
    end
  end

  def fake_machine(root_path: Dir.pwd, communicator: :ssh, hostname: nil, box: "hako/debian-13")
    comm = FakeCommunicator.new
    ui   = double("ui", info: nil, warn: nil, detail: nil, color?: false)
    env  = double("env", root_path: Pathname.new(root_path), ui: ui)
    vm   = double("vm", communicator: communicator, hostname: hostname, box: box)
    guest = double("guest", capability?: false)
    double("machine", communicate: comm, ui: ui, env: env,
           config: double("config", vm: vm), guest: guest)
  end
end

RSpec.configure do |c|
  c.include SpecHelpers
end
