create
======

Create a jail uning any available bootstrapped release. To create a jail,
simply provide a name, bootstrapped release, and IP address.

The format is ``bastille create NAME RELEASE IP [INTERFACE]``

Note that the ``interface`` is optional. Bastille will use the default interface
that is configured when running the setup command. See ``bastille setup -l`` or
``bastille setup -s``.

.. code-block:: shell

  ishmael ~ # bastille create folsom 11.3-RELEASE 10.17.89.10 [INTERFACE]

  RELEASE: 11.3-RELEASE.
  NAME: folsom.
  IP: 10.17.89.10.

This command will create a 11.3-RELEASE jail, assigning the 10.17.89.10 ip
address to the new jail.

.. code-block:: shell

   ishmael ~ # bastille create alcatraz 13.2-RELEASE 10.17.89.113/24

The above code will create a jail with a /24 mask.  At the time of this
documentation you can only use CIDR notation, and not use a netmask
255.255.255.0 to accomplish this.

I recommend using private (rfc1918) ip address ranges for your container.  These
ranges include:

- 10.0.0.0/8 - 172.16.0.0/12 - 192.168.0.0/16

Bastille does its best to validate the submitted ip is valid. This has not been
thouroughly tested. I generally use the 10/8 range.

A couple of notes about the created jails.  First, MOTD has been disabled inside
of the jails because it does not give information about the jail, but about the
host system.  This caused confusion for some users, so we implemented the
.hushlogin which silences the MOTD at login.

Also, uname does not work from within a jail.  Much like MOTD, it gives you the
version information about the host system instead of the jail.  If you need to
check the version of freebsd running on the jail use the freebsd-version command
to get accurate information.

Bastille can create many different types of jails, along with many different
options. See the below help output.

.. code-block:: shell

  ishmael ~ # bastille create help
  Usage: bastille create [option(s)] NAME RELEASE IP [INTERFACE]"

      Options:

      -B | --bridge                   Enable VNET. INTERFACE must be a bridge.
      -C | --clone                    Create a clone jail (ZFS only).
      -D | --dual                     Use dual (IPv4+6) networking (IP=[inherit|ip_hostname] only).
           --cmd VALUE                Specify an alternative image cmd (OCI only).
      -E | --empty                    Create an empty jail (NAME only).
           --entrypoint VALUE         Specify an alternative image entrypoint (OCI only).
      -e | --env KEY=VALUE            Specify additional environment variables (OCI only).
      -g | --gateway IP               Specify a default router/gateway.
      -L | --linux                    Create a Linux jail (experimental).
      -M | --mac TYPE                 Specify a MAC address type (VNET only).
      -n | --nameserver IP            Specify nameserver(s) for the jail. Comma-separated.
           --no-boot                  Set boot=off.
           --no-validate              Do not validate the release name.
           --no-ip                    Create jail without an ip (VNET only).
      -O | --oci                      Create an OCI jail (experimental).
      -p | --priority VALUE           Set priority value.
      -P | --passthrough              Enable VNET. INTERFACE is used as-is.
           --tags TAG1,TAG2           Apply specified tag(s) to jail. Comma-separated.
      -T | --thick                    Create a thick jail.
      -v | --vlan VLANID              Set VLAN ID (VNET only).
           --volume HOST JAIL         Specify a volume to mount (OCI only).
      -V | --vnet                     Enable VNET. INTERFACE must be a physical interface.
      -Z | --zfs-opts zfs,options     Custom zfs options. Comma-separated.