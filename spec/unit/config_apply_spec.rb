# frozen_string_literal: true

require_relative "../spec_helper"

describe VagrantPlugins::OpenVox::Config::OpenVoxApply do
  around do |ex|
    Dir.mktmpdir do |dir|
      @root = dir
      ex.run
    end
  end

  let(:machine) { fake_machine(root_path: @root) }

  def errors
    subject.finalize!
    subject.validate(machine)["openvox_apply provisioner"]
  end

  it "defaults to manifests/default.pp like the puppet provisioner" do
    subject.finalize!
    expect(subject.manifests_path).to eq([:host, "manifests"])
    expect(subject.manifest_file).to eq("default.pp")
    expect(subject.environment_path).to be_nil
    expect(subject.temp_dir).to eq("/tmp/vagrant-openvox")
  end

  it "reports a missing manifests path" do
    expect(errors.join).to include("manifests path does not exist")
  end

  it "uses environment mode with production by default" do
    FileUtils.mkdir_p(File.join(@root, "environments", "production"))
    subject.environment_path = "environments"
    expect(errors).to be_empty
    expect(subject.environment).to eq("production")
    expect(subject.environment_path).to eq([:host, "environments"])
    expect(subject.manifests_path).to be_nil
  end

  it "reports a missing environment" do
    FileUtils.mkdir_p(File.join(@root, "environments"))
    subject.environment_path = "environments"
    subject.environment = "staging"
    expect(errors.join).to include("staging was not found")
  end

  it "reports missing module paths" do
    FileUtils.mkdir_p(File.join(@root, "manifests"))
    FileUtils.touch(File.join(@root, "manifests", "default.pp"))
    subject.module_path = ["modules", "site"]
    expect(errors.size).to eq(2)
  end

  it "merges facter hashes" do
    other = described_class.new
    subject.facter = { "a" => 1 }
    other.facter = { "b" => 2 }
    expect(subject.merge(other).facter).to eq("a" => 1, "b" => 2)
  end
end
