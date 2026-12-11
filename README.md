# vagrant-openvox

Vagrant provisioners for [OpenVox](https://docs.openvoxproject.org/), the
community fork of Puppet. They work like Vagrant's built-in
[`puppet`](https://developer.hashicorp.com/vagrant/docs/provisioning/puppet_apply)
and [`puppet_server`](https://developer.hashicorp.com/vagrant/docs/provisioning/puppet_agent)
provisioners, and they install OpenVox on the guest first when it is missing,
so any plain box will do.

| Provisioner       | Runs                                   | Mirrors                     |
| ----------------- | -------------------------------------- | --------------------------- |
| `openvox_apply`   | `puppet apply` with your manifests     | `puppet` (puppet apply)     |
| `openvox_agent`   | `puppet agent --onetime` to a server   | `puppet_server` (agent)     |
| `openvox_install` | only the install step                  | `vagrant-puppet-install`    |

## Install

```bash
vagrant plugin install vagrant-openvox
```

From a checkout:

```bash
gem build vagrant-openvox.gemspec && vagrant plugin install ./vagrant-openvox-0.1.0.gem
```

## Quick start

```ruby
Vagrant.configure("2") do |config|
  config.vm.box     = "hako/ubuntu-26.04"
  config.vm.box_url = "https://darkn3rd.github.io/hako/ubuntu-26.04.json"

  config.vm.provision "openvox_apply" do |ov|
    ov.environment_path = "environments"
    ov.environment      = "production"
  end
end
```

`vagrant up` adds the Vox Pupuli package repository, installs `openvox-agent`,
shares `environments/` with the guest, and runs `puppet apply`.

## Installing OpenVox

All three provisioners take these options. The defaults install the latest
OpenVox 8 when the guest has no `puppet` binary, and leave an existing install
alone.

| Option                | Default    | Meaning |
| --------------------- | ---------- | ------- |
| `install`             | `true`     | `true` installs when OpenVox is missing or the pinned `version` differs; `:force` runs the installer every time; `false` never installs. |
| `version`             | `:latest`  | An exact `openvox-agent` version such as `"8.23.1"`. |
| `collection`          | `"openvox8"` | The package collection: `openvox7`, `openvox8` or `openvox9`. Taken from `version` when that is pinned. |
| `extra_packages`      | `[]`       | More packages to install from the collection, such as `["openvox-server"]`. |
| `platform`            | detected   | The repository platform, for guests the installer cannot detect: `el-9`, `fedora-44`, `amazon-2023`, `sles-15`, `debian12`, `ubuntu24.04`. |
| `release_package_url` | derived    | A full URL of the release package, for a mirror. |

The installer ([install_openvox.sh](lib/vagrant-openvox/scripts/install_openvox.sh))
reads `/etc/os-release`, downloads the matching release package from
`apt.voxpupuli.org` or `yum.voxpupuli.org`, and installs with apt, dnf/yum or
zypper. It knows Debian, Ubuntu (and derivatives such as Mint), RHEL and its
rebuilds (Rocky, AlmaLinux, Oracle, CentOS), Fedora, Amazon Linux and SLES.
Which distribution versions a collection has depends on Vox Pupuli's
repositories; OpenVox 9, for example, has no EL 7 or Ubuntu 20.04 packages.

The script runs on its own too, which helps when checking a new platform:

```bash
sudo sh install_openvox.sh -c openvox8 -v 8.23.1
sh install_openvox.sh -n          # dry run: print what it would do
```

> [!IMPORTANT]
> On Windows guests, use a box with OpenVox already installed. Automatic
> installation is currently unavailable. Set `install = false` to silence the
> installer warning.

## `openvox_apply`

Takes every option of Vagrant's `puppet` provisioner with the same meaning
and defaults: `binary_path`, `facter`, `structured_facts`,
`hiera_config_path`, `manifest_file`, `manifests_path`, `module_path`,
`environment`, `environment_path`, `environment_variables`, `options`,
`synced_folder_type`, `synced_folder_args`, `temp_dir` and
`working_directory`. See the
[Vagrant docs](https://developer.hashicorp.com/vagrant/docs/provisioning/puppet_apply).

Differences from the built-in provisioner:

- `temp_dir` defaults to `/tmp/vagrant-openvox`.
- The default module path appended to `--modulepath` is
  `/etc/puppetlabs/code/modules`, where OpenVox (and Puppet 4 and later)
  looks, rather than the old `/etc/puppet/modules`.
- The deprecated `nfs` setting is gone; use `synced_folder_type = "nfs"`.

```ruby
config.vm.provision "openvox_apply" do |ov|
  ov.version           = "8.23.1"
  ov.environment_path  = "environments"
  ov.environment       = "production"
  ov.hiera_config_path = "hiera.yaml"
  ov.facter            = { "role" => "web" }
  ov.options           = ["--verbose"]
end
```

## `openvox_agent`

Takes every option of Vagrant's `puppet_server` provisioner: `binary_path`,
`client_cert_path`, `client_private_key_path`, `facter`, `options`,
`puppet_node` and `puppet_server`. `server` and `node` are accepted as
shorter names for the last two. See the
[Vagrant docs](https://developer.hashicorp.com/vagrant/docs/provisioning/puppet_agent).

The agent finds `puppet` in `/opt/puppetlabs/bin` when root's `PATH` does
not include it, which the built-in provisioner does not.

```ruby
config.vm.provision "openvox_agent" do |ov|
  ov.server  = "openvox.example.test"
  ov.options = ["--verbose", "--waitforcert", "30"]
end
```

## `openvox_install`

Installs OpenVox and stops, for setups that run OpenVox some other way or
that need an OpenVox server:

```ruby
config.vm.provision "openvox_install" do |ov|
  ov.collection     = "openvox8"
  ov.extra_packages = ["openvox-server"]
end
```

## Moving from the built-in provisioners

Rename the provisioner and keep the block:

| Before                                        | After                                     |
| --------------------------------------------- | ----------------------------------------- |
| `config.vm.provision "puppet" do \|puppet\|`        | `config.vm.provision "openvox_apply" do \|puppet\|` |
| `config.vm.provision "puppet_server" do \|puppet\|` | `config.vm.provision "openvox_agent" do \|puppet\|` |

## Examples

- [examples/apply](examples/apply): `puppet apply` with an environment and a
  module, on Debian and Rocky Linux.
- [examples/agent](examples/agent): an OpenVox server and an agent that
  checks in with it.

> [!WARNING]
> The server in the agent example automatically signs every certificate
> request. Use it only in an isolated test environment.

Both Vagrantfiles load the plugin from the checkout when it is not installed.
The examples use `hako/debian-13` and `hako/rockylinux-10`. Vagrant selects
the host architecture from the catalog. Both boxes are available for
`arm64` and `amd64` with VirtualBox and libvirt. [Hako box catalogs](https://github.com/darkn3rd/hako)

To try another box, set `DEBIAN_BOX` or `ROCKY_BOX` for the apply example,
or `BOX` for the agent example.

## Using publicly available Vagrant boxes

Save any of these snippets as a `Vagrantfile` in a new directory. Run
`vagrant up --provider=virtualbox`, or use `--provider=libvirt` with a
compatible box and an installed libvirt provider.

### Official Rocky Linux 9

Rocky publishes separate x86_64 downloads for VirtualBox and libvirt.
This Vagrantfile selects the download for your provider and disables the
default `/vagrant` share so it can boot without VirtualBox shared folders.
[Official Rocky Linux 9 images](https://download.rockylinux.org/pub/rocky/9/images/x86_64/)

```ruby
ROCKY_IMAGES = "https://download.rockylinux.org/pub/rocky/9/images/x86_64"

Vagrant.configure("2") do |config|
  config.vm.box = "rocky9-official"
  config.vm.synced_folder ".", "/vagrant", disabled: true

  config.vm.provider "virtualbox" do |vb, override|
    override.vm.box_url = "#{ROCKY_IMAGES}/Rocky-9-Vagrant-Vbox.latest.x86_64.vagrant.virtualbox.box"
    vb.check_guest_additions = false
    vb.functional_vboxsf = false
  end

  config.vm.provider "libvirt" do |_libvirt, override|
    override.vm.box_url = "#{ROCKY_IMAGES}/Rocky-9-Vagrant-Libvirt.latest.x86_64.vagrant.libvirt.box"
  end
end
```

### CloudSOE Debian 13

CloudSOE publishes Debian 13 for AMD64 with VirtualBox and libvirt.
The metadata URL lets Vagrant select the download for your provider.
[CloudSOE Debian 13](https://cloudsoe.com/repository/vagrant/debian-13)

```ruby
Vagrant.configure("2") do |config|
  config.vm.box     = "cloudsoe/debian-13"
  config.vm.box_url = "https://boxes.cloudsoe.com/cloudsoe/debian-13.json"
end
```

### Bento Ubuntu 26.04

Vagrant resolves this box by name through its registry.

> [!NOTE]
> BentoÃ¢â‚¬â„¢s Ubuntu 26.04 box (version `202606.01.0`) can take about two
> extra minutes to start with `vagrant up` because a network interface
> configuration mismatch causes the guest to wait for networking to come online.
> See [Bento issue #1709](https://github.com/chef/bento/issues/1709) for details.

```ruby
Vagrant.configure("2") do |config|
  config.vm.box = "bento/ubuntu-26.04"
end
```

## Development

[mise](https://mise.jdx.dev/) installs the tools and runs the tasks. Most
development tasks select `Makefile.win` on Windows and `Makefile` elsewhere.
The installer and integration tests also have standalone PowerShell runners.

```bash
mise run deps
```

`mise run doctor` checks development tools on the shell's `PATH` and the
default VirtualBox provider on POSIX and Windows. It prints the executable found
on the invoking shell's `PATH`, including mise shims. A separate warning shows
when that executable fails its version check. If the mise shims directory is
absent, the doctor prints a warning with setup instructions even when all tools
resolve. On POSIX it also looks for missing tools under mise's installs directory. `mise run lint` and
`mise run release` provide their mise-managed tools to those tasks. Direct Make
targets require the tools to be on the shell's `PATH`.

> [!TIP]
> ShellCheck is scoped to the lint and release tasks. `mise run deps` installs
> task tools. To run the shim directly, select a default (for example,
> `mise use --global shellcheck@0.12.0`) and enable
> shell activation or shims, or install them directly on `PATH` (for example,
> `brew install shellcheck`).

| Task             | Does |
| ---------------- | ---- |
| `test`           | `test-unit` and `test-installer` |
| `test-unit`      | the rspec specs, on Vagrant's own Ruby (they need Vagrant's library); rspec goes into `.gems/` |
| `test-installer` | dry-run checks of the install script |
| `test-integration` | brings up the examples on real VMs, checks each guest, destroys them (several minutes; not part of `test` or `release`) |
| `lint`           | shellcheck on the shell scripts |
| `build`          | the gem, into `pkg/` |
| `install` / `uninstall` | the built gem into or out of Vagrant |
| `clean`          | deletes `pkg/` and `.gems/` |
| `versions`       | Vagrant, installed plugin and checkout versions |

`test-integration` checks that `puppet apply` and the agent ran on each
guest and that a second provision skips the install. It keeps its Vagrant
state in `.vagrant-integration/`, so VMs you started from `examples/` are
left alone.

> [!CAUTION]
> The integration runner destroys its test VMs at the end of the run.
> Set `KEEP=1` before running it if you need the VMs for debugging.

The runner takes these settings from the environment:

| Variable | Default | Meaning |
| -------- | ------- | ------- |
| `PROVIDER` | `virtualbox` | Vagrant provider |
| `EXAMPLES` | `apply agent` | which examples to run (a `make` variable, or pass the example names to `mise run test-integration`) |
| `OPENVOX_PIN` | unset | an older version, such as `8.33.1`; the apply test then also checks the downgrade |
| `DEBIAN_BOX`, `ROCKY_BOX`, `BOX` | see the examples | boxes to test on |
| `KEEP` | unset | `1` leaves the VMs running for debugging |

```bash
OPENVOX_PIN=8.33.1 mise run test-integration
```

On Windows, use the same mise tasks or call the PowerShell runners directly:

```powershell
.\test\installer\run.ps1
.\test\integration\run.ps1 apply
```

The installer runner needs a POSIX shell because it tests the same Linux
installer and fixtures as the shell runner. It can use Git for Windows or
another shell specified with `-Shell`. The integration runner uses Windows
Vagrant directly. Omit `apply` to run both examples, or pass `agent` to run
the server and agent example only.

To use GNU Make directly on Windows:

```powershell
make -f Makefile.win test
make -f Makefile.win test-integration EXAMPLES=apply
make -f Makefile.win build
```

The Windows Makefile uses VagrantÃ¢â‚¬â„¢s embedded Ruby. Set `VAGRANT_EMBEDDED` to
VagrantÃ¢â‚¬â„¢s `embedded` directory if Vagrant is installed in a custom location.

Releasing: bump `VERSION` in
[version.rb](lib/vagrant-openvox/version.rb), update the changelog, commit
and push, then:

```bash
mise run release
```

That runs `check-release` (clean pushed tree, version not yet tagged or on
RubyGems), `lint` and `test`, then `publish` (`gem push`, which asks for an
MFA code), `tag` and `github-release` (the gem attached). Each step is also
its own task.

## License

MIT
