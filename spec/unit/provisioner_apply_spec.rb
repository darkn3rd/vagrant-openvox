# frozen_string_literal: true

require_relative "../spec_helper"

describe VagrantPlugins::OpenVox::Provisioner::OpenVoxApply do
  around do |ex|
    Dir.mktmpdir do |dir|
      @root = dir
      ex.run
    end
  end

  let(:machine) { fake_machine(root_path: @root) }
  let(:root_config) do
    vm = double("vm")
    allow(vm).to receive(:synced_folder) { |*args| synced << args }
    double("root_config", vm: vm)
  end
  let(:synced) { [] }

  def provisioner(&block)
    config = VagrantPlugins::OpenVox::Config::OpenVoxApply.new
    block&.call(config)
    config.finalize!
    described_class.new(machine, config).tap { |p| p.configure(root_config) }
  end

  it "shares the environment and runs puppet apply in environment mode" do
    p = provisioner do |c|
      c.environment_path = "environments"
      c.module_path = "modules"
      c.facter = { "tier" => "dev" }
      c.environment_variables = { "FOO" => "bar" }
    end
    p.instance_variable_set(:@manifest_file, "/tmp/vagrant-openvox/environments/production/manifests")

    guest_paths = synced.map { |s| s[1] }
    expect(guest_paths).to include("/tmp/vagrant-openvox/environments")
    expect(guest_paths.grep(%r{/tmp/vagrant-openvox/modules-})).not_to be_empty

    cmd = p.build_command
    expect(cmd).to start_with("FOO=\"bar\" FACTER_tier='dev' puppet apply --modulepath '/tmp/vagrant-openvox/modules-")
    expect(cmd).to include(":/etc/puppetlabs/code/modules'")
    expect(cmd).to include("--detailed-exitcodes --environmentpath /tmp/vagrant-openvox/environments/ --environment production")
    expect(cmd).to end_with(" /tmp/vagrant-openvox/environments/production/manifests")
  end

  it "uses manifests_path and manifest_file in manifest mode" do
    p = provisioner { |c| c.manifest_file = "site.pp" }
    cmd = p.build_command
    expect(cmd).to match(%r{puppet apply --color=false --detailed-exitcodes /tmp/vagrant-openvox/manifests-\h+/site\.pp\z})
  end
end
