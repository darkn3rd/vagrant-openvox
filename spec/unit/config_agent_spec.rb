# frozen_string_literal: true

require_relative "../spec_helper"

describe VagrantPlugins::OpenVox::Config::OpenVoxAgent do
  let(:machine) { fake_machine }

  it "defaults the server to puppet" do
    subject.finalize!
    expect(subject.puppet_server).to eq("puppet")
    expect(subject.validate(machine)["openvox_agent provisioner"]).to be_empty
  end

  it "accepts server and node as aliases" do
    subject.server = "openvox.local"
    subject.node = "web1"
    subject.finalize!
    expect(subject.puppet_server).to eq("openvox.local")
    expect(subject.puppet_node).to eq("web1")
  end

  it "requires both a client cert and key, and a node name" do
    subject.client_cert_path = "missing.pem"
    subject.finalize!
    errors = subject.validate(machine)["openvox_agent provisioner"].join("\n")
    expect(errors).to include("Both a client certificate and private key")
    expect(errors).to include("could not be found")
    expect(errors).to include("`puppet_node` is required")
  end
end
