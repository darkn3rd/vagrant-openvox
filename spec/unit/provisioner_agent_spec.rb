# frozen_string_literal: true

require_relative "../spec_helper"

describe VagrantPlugins::OpenVox::Provisioner::OpenVoxAgent do
  let(:machine) { fake_machine(hostname: hostname) }
  let(:hostname) { nil }
  let(:config) do
    VagrantPlugins::OpenVox::Config::OpenVoxAgent.new.tap do |c|
      c.server = "openvox.local"
      c.facter = { "role" => "web" }
      c.options = "--verbose"
      c.finalize!
    end
  end
  subject { described_class.new(machine, config) }

  it "builds the agent command with the box name as certname" do
    expect(subject.build_command).to eq(
      "FACTER_role='web' puppet agent --onetime --no-daemonize --verbose " \
      "--certname hako/debian-13 --color=false --server openvox.local " \
      "--detailed-exitcodes || [ $? -eq 2 ]"
    )
  end

  context "when the VM has a hostname" do
    let(:hostname) { "web1.local" }

    it "leaves the certname to the hostname" do
      expect(subject.build_command).not_to include("--certname")
    end
  end

  it "falls back to /opt/puppetlabs/bin when puppet is not in PATH" do
    machine.communicate.test_results["test -x /opt/puppetlabs/bin/puppet"] = true
    subject.verify_binary("puppet")
    expect(subject.build_command).to include("/opt/puppetlabs/bin/puppet agent")
  end

  it "raises when puppet is nowhere" do
    expect { subject.verify_binary("puppet") }
      .to raise_error(VagrantPlugins::OpenVox::Errors::BinaryNotFound)
  end
end
