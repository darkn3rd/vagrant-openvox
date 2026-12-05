# frozen_string_literal: true

require_relative "../spec_helper"

describe VagrantPlugins::OpenVox::Installer do
  let(:machine) { fake_machine }
  let(:comm) { machine.communicate }
  let(:config) do
    VagrantPlugins::OpenVox::Config::OpenVoxInstall.new.tap do |c|
      yield_config(c)
      c.finalize!
    end
  end
  let(:installer) { described_class.new(machine, config) }

  def yield_config(_c); end

  def puppet_installed(version)
    comm.test_results["test -x /opt/puppetlabs/bin/puppet"] = true
    comm.stdout_for["puppet --version"] = "#{version}\n"
  end

  def ran_installer?
    comm.sudo_commands.any? { |c| c.start_with?("sh /tmp/vagrant-openvox-install.sh") }
  end

  it "installs when puppet is missing" do
    installer.ensure_installed!
    expect(comm.uploads.first.last).to eq("/tmp/vagrant-openvox-install.sh")
    expect(comm.sudo_commands).to include("sh /tmp/vagrant-openvox-install.sh -c openvox8 -v latest")
  end

  it "skips when any version is installed and latest is wanted" do
    puppet_installed("8.23.1")
    installer.ensure_installed!
    expect(ran_installer?).to be(false)
  end

  context "with a pinned version" do
    def yield_config(c)
      c.version = "8.24.0"
    end

    it "reinstalls when the installed version differs" do
      puppet_installed("8.23.1")
      installer.ensure_installed!
      expect(comm.sudo_commands).to include("sh /tmp/vagrant-openvox-install.sh -c openvox8 -v 8.24.0")
    end

    it "skips when the installed version matches" do
      puppet_installed("8.24.0")
      installer.ensure_installed!
      expect(ran_installer?).to be(false)
    end
  end

  context "with install = :force" do
    def yield_config(c)
      c.install = :force
    end

    it "always runs the installer" do
      puppet_installed("8.23.1")
      installer.ensure_installed!
      expect(ran_installer?).to be(true)
    end
  end

  context "with install = false" do
    def yield_config(c)
      c.install = false
    end

    it "never runs the installer" do
      installer.ensure_installed!
      expect(comm.uploads).to be_empty
    end
  end

  context "with extra packages, platform and release URL" do
    def yield_config(c)
      c.extra_packages = %w[openvox-server]
      c.platform = "el-9"
      c.release_package_url = "https://mirror.example/r.rpm"
    end

    it "passes them to the script" do
      installer.ensure_installed!
      expect(comm.sudo_commands).to include(
        "sh /tmp/vagrant-openvox-install.sh -c openvox8 -v latest -p openvox-server " \
        "-P el-9 -u https://mirror.example/r.rpm"
      )
    end

    it "installs when an extra package is missing even if puppet is present" do
      puppet_installed("8.23.1")
      installer.ensure_installed!
      expect(ran_installer?).to be(true)
    end
  end

  it "raises when the installer fails" do
    comm.exit_for["sh /tmp/vagrant-openvox-install.sh"] = 1
    expect { installer.ensure_installed! }
      .to raise_error(VagrantPlugins::OpenVox::Errors::InstallFailed, /exit status 1/)
  end

  it "skips with a warning on Windows guests" do
    m = fake_machine(communicator: :winrm)
    expect(m.ui).to receive(:warn)
    described_class.new(m, config).ensure_installed!
    expect(m.communicate.uploads).to be_empty
  end
end
