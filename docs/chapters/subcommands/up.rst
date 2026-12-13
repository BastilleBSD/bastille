up
==

Bastille supports a highly experimental ``up`` subcommand, which parses a ``bastille-compose.yml`` file and deploys an
OCI jail in ``${PWD}``. We will use audiobookshelf from daemonless.io as an example:

.. code-block:: yaml

  services:
    audiobookshelf:
      name: audiobookshelf
      image: "ghcr.io/daemonless/audiobookshelf:latest"
      network:
        mode: nat
        interface: bastille0
        ip: 10.1.1.2
      environment:
        - PUID=1000  # User ID for the application process
        - PGID=1000  # Group ID for the application process
        - TZ=UTC  # Timezone for the container
      volumes:
        - "/host/path/audiobookshelf:/config"
        - "/host/path/audiobookshelf/metadata:/metadata"
        - "/host/path/audiobookshelf/audiobooks:/audiobooks"
      ports:
        - "13378:13378"

Bastille will use ``image`` as the image base, ``name`` as the jail name, save all
the ``environment`` variables, and forward the ports under ``ports`` (if ``mode: nat``).
Volumes will be mounted in the specified places. If no ``volumes`` annotation is supplied,
Bastille will mount any volumes defined by the image at ``${bastille_volumesdir}/${jail}``.

For the ``up`` sub-command, Bastille will look for a ``.env`` file in ``${PWD}``.
Each line must be in the format of ``KEY=VALUE``. Blank lines and lines starting
with comments (``#``) are ignored, and surrounding single or double quotes on a value are
removed. The file is read as data and is never executed, so values are taken
literally: ``$`` and ``$(...)`` inside a ``.env`` value are not expanded.

If the ``-u|--update`` option is passed, Bastille will first update the image
before deploying the service.

.. attention::

   The ``up`` sub-command is highly experimental and might be removed in a future
   version of Bastille.

See also :doc:`/chapters/jails/jail-types`

Variable Interpolation
----------------------

Every value in ``bastille-compose.yml`` (not keys) can use variables from the
``.env`` file. Supported forms are ``$VAR``, ``${VAR}``, ``${VAR:-default}``,
``${VAR-default}`` and ``${VAR:+alternate}``. Use ``$$`` for a literal ``$``.

Variables come only from the ``.env`` file. Variables set in the calling shell
are ignored, so ``VAR=value bastille up`` has no effect. If a variable is not
defined in ``.env``, the default is used if there is one, and otherwise the
value is empty. ``${VAR:-default}`` also uses the default when the variable is
set but empty, while ``${VAR-default}`` only uses it when the variable is unset.

Command substitution (backticks or ``$(...)``) in the compose file is rejected.

Supported Annotations
---------------------

Bastille supports the following annotations, including their indentation level.
The indentation levels are important. Bastille will not detect any indents beyond
0, 2, 4, 6 and 8.

.. code-block:: yaml

  project: generic_project_name
  services:
    generic_service_1:
      name: generic_service_1
      image: IMAGE_URL
      command: COMMAND
      entrypoint: ENTRYPOINT
      network:
        mode: MODE
        interface: INTERFACE
        ip: IP
        mac_type: TYPE
      ports:
        - HOST:JAIL
      environment:
        - KEY=VALUE
        - KEY2=VALUE2
      volumes:
        - /host/path:/jail/path
      depends_on:
        - generic_service_2

``project:`` This can be any generic name for your project stack. This option
should not be indented at all, and is optional. This option can also
be called ``name:``.

``services:`` This defines any services in your stack. This option should
not be indented, but each defined service should be indented by 2 spaces.
These are required for Bastille to actually deploy a stack. You can have 1, or
as many services as you need.

``name:`` This option defines what the jail running the service will be called.
You can also use ``container_name`` to make pre-existing ``*-compose.yml`` files easier
to work with. This should be indented with 4 spaces.

``image:`` The image url that will be used for the service. This should be indented by 4 spaces.

``command:`` This option should be indented by 4 spaces, and defines
a custom ``cmd`` for the image. This is optional.

``entrypoint:`` This option should be indented by 4 spaces, and defines
a custom ``entrypoint`` for the image. This is optional.

``network:`` This option must be indented by 4 spaces and defines the
network stack for the service. See the following 4 options.

``mode:`` This option must be indented by 6 spaces, and underneath
the ``network`` option. Valid modes are ``nat``, ``shared``, ``host``,
``vnet``, and ``bridge``. ``bridge`` mode will use the ``--bridge`` option when
creating the jail. ``vnet`` mode will use the ``--vnet`` option. ``host`` mode
will set the IP address to ``inherit``, while ``nat`` and ``shared`` will behave
as in ``bastille create``. If you want ports forwarded to the jail, use ``nat``. If
you don't want them forwarded, use the ``shared`` option.

``interface:`` This option should be indented by 6 spaces, and underneath
the ``network`` option. It specifies the interface the jail will be connected
to. This option is ignored if ``mode`` is set to ``host``.

``ip:`` This option must be indented by 6 spaces, and underneath
the ``network`` option. It defines the IP address that will be assigned to
the jail. This option is ignored if ``mode`` is set to ``host``.

``mac_type:`` This option must be indented by 6 spaces, and underneath
the ``network`` option. It defines the MAC address type as in the ``-M|--mac`` flag.
This option is ignored if ``mode`` is not ``vnet`` or ``bridge``.

``ports:`` This option must be indented by 4 spaces. Any following lines
must be in the format of ``- HOST_PORT:JAIL_PORT`` and must be indented
by 6 spaces. You can also do ``- HOST_PORT:JAIL_PORT/PROTOCOL``.
The default is to use tcp. Ports can also be as shown below:

.. code-block:: yaml

      ports:
        - host: 8000
          jail: 8000
          protocol: udp

The dash (``-``) character starts a list, which Bastille will auto-detect
and handle the options appropriately. Allowed keys for the long format
are ``host``, ``jail`` and ``protocol``.

``environment:`` This option must be indented by 4 spaces. Any following lines
must be indented by 6 spaces. If an environment option starts with a dash
(``-``), it must be in the format ``- KEY=VALUE``. If it does not start with a
dash, it must be in the format ``KEY: VALUE``.

``volumes:`` This option must be indented by 4 spaces. Any following lines
must be in the format of ``- HOST_PATH:JAIL_PATH`` and must be indented by 6 spaces.
You can also do ``- HOST_PATH:JAIL_PATH:ro`` to make the mount be read-only.
All volume options must start with a dash (``-``).

``depends_on:`` This option must be indented by 4 spaces. Any following lines
must be in the format of ``- service_name`` and must be indented by 6 spaces.
Any ``service_name`` defined under ``depends_on`` must also be included in the
stack. Any services underneath the ``depends_on`` options must
start with a dash (``-``).

Bastille will create a jail for each ``service``, and name it after the
service defined name. If ports are specified, and mode is set to ``nat``, Bastille
will also forward them to that jail.

.. code-block:: shell

  ishmael ~ # bastille up help
  Usage: bastille up [option(s)]

      Options:

      -u | --update     Update image(s) before deploying service(s).