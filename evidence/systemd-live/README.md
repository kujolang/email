# Live Linux systemd evidence

The receipt records activation of all five hardened units in a local x86_64
Ubuntu 24.04 systemd VM. The test verifies the unprivileged service identity,
installed working directory, loopback listeners, a 130-second soak, automatic
recovery after a forced webhook-service `SIGKILL`, and enabled-service recovery
after a VM stop/start cycle.

The fixture uses ephemeral self-signed TLS material and loopback listeners. It
contains no credential, key, message content or public-network claim. Raw
systemd output is retained by the `systemd-live-certification` Muzzle run.
