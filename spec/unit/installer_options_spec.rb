# frozen_string_literal: true

require_relative "../spec_helper"

describe VagrantPlugins::OpenVox::Config::OpenVoxInstall do
  let(:machine) { fake_machine }

  def finalized
    subject.finalize!
    subject
  end

  it "defaults to installing the latest openvox8 when missing" do
    c = finalized
    expect(c.install).to be(true)
    expect(c.version).to eq(:latest)
    expect(c.collection).to eq("openvox8")
    expect(c.extra_packages).to eq([])
    expect(c.validate(machine)["openvox_install provisioner"]).to be_empty
  end

  it "derives the collection from a pinned version" do
    subject.version = "9.1.0"
    expect(finalized.collection).to eq("openvox9")
  end

  it "accepts the string 'force' and 'latest'" do
    subject.install = "force"
    subject.version = "latest"
    expect(finalized.install).to eq(:force)
    expect(subject.version).to eq(:latest)
  end

  it "rejects a partial version" do
    subject.version = "8.23"
    errors = finalized.validate(machine)["openvox_install provisioner"]
    expect(errors.join).to include("full version")
  end

  it "rejects a version outside the collection" do
    subject.version = "8.23.1"
    subject.collection = "openvox9"
    errors = finalized.validate(machine)["openvox_install provisioner"]
    expect(errors.join).to include("is not in `collection` openvox9")
  end

  it "rejects an unknown collection and install value" do
    subject.collection = "puppet8"
    subject.install = :sometimes
    errors = finalized.validate(machine)["openvox_install provisioner"]
    expect(errors.size).to eq(2)
  end
end
