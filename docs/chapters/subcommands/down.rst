down
====

Bastille also supports an experimental ``down`` subcommand, which parses a ``bastille-compose.yml`` file
and destroys any specified services/jails. To keep things simple, we will use the same audiobookshelf image from
daemonless.io described in the ``up`` subcommand as an example:

.. code-block:: shell

  services:
    audiobookshelf:
      name: audiobookshelf
      image: "ghcr.io/daemonless/audiobookshelf:latest"
      network:
        - mode: nat
        - interface: bastille0
        - ip: 10.1.1.2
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

Bastille will remove all services described in ``bastille-compose.yml`` by destroying
the jails created using the ``up`` subcommand.

Be careful when using the ``down`` subcommand if you have not mounted any of the volumes.
Bastille will destroy the entire jail, so no data will be retained. Make sure to back up
your data if you did not specify any mount points.

.. attention::

   The ``down`` sub-command is highly experimental and might be removed in a future
   version of Bastille.

See also :doc:`/chapters/jails/jail-types`

Supported Annotations
---------------------

For a list of supported annotations, see the ``up`` subcommand documentation.

.. code-block:: shell

  ishmael ~ # bastille down help
  Usage: bastille down [option(s)]"
