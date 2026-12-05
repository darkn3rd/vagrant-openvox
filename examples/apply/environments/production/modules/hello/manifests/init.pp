# Writes a file that shows OpenVox ran, with a fact passed from Vagrant.
class hello {
  file { '/etc/motd.d':
    ensure => directory,
  }

  file { '/etc/motd.d/openvox':
    ensure  => file,
    content => "Configured by OpenVox ${facts['puppetversion']} on ${facts['os']['name']} ${facts['os']['release']['full']} (role: ${facts['vagrant_role']})\n",
  }
}
