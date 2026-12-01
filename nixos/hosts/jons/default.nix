{
  lib,
  pkgs,
  ...
}:
{
  networking = {
    hostName = "JONS";
    hostId = "def10002";
    nat.externalInterface = lib.mkForce "enp12s0";
  };

  # Created with: zfs create -o mountpoint=/var/lib/nix-build
  #   -o utf8only=off -o normalization=none -o atime=off
  #   -o compression=off -o sync=disabled zpool/nix-build
  fileSystems."/var/lib/nix-build" = {
    device = "zpool/nix-build";
    fsType = "zfs";
    options = [ "zfsutil" ];
  };

  # Package tests may create filenames that are not valid UTF-8.
  nix.settings.build-dir = "/var/lib/nix-build";
  systemd.services.nix-daemon.unitConfig.RequiresMountsFor = [ "/var/lib/nix-build" ];

  # Override docker storage driver for ZFS (this host still uses ZFS)
  virtualisation.docker.storageDriver = "zfs";

  # GitHub Actions runner, registered at the enterprise level. The PAT
  # comes from 1Password via opnix (op://machines/GitHub Runner/credential).
  services.github-runner-fleet = {
    enable = false;
    runners.enterprise = {
      url = "https://github.com/enterprises/MAHDTech";
      runnerGroup = "tars-cloud";
    };
  };

  environment.sessionVariables = {
    # Use the Intel Arc B580 as the sole display renderer (both the HP Z43 on
    # HDMI-A-3 and the Smart TV on HDMI-A-2 are connected to it).
    # cosmic-comp resolves a bare value against /dev/dri (see determine_primary_gpu
    # / try_parse_dev_from_str in cosmic-comp), so this must NOT be an absolute
    # path. The udev symlink below gives us a stable name to point at.
    COSMIC_RENDER_DEVICE = "intel-gpu";

    # Force the Kogan Smart TV connector off while dont-sleep is active so its
    # standby HPD pulses do not leak VRAM in cosmic-comp overnight, then restore
    # normal detection ("detect") when dont-sleep exits.
    DONT_SLEEP_DRM_OFF = "intel-gpu:HDMI-A-2";
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="drm", KERNEL=="card*", KERNELS=="0000:03:00.0", SYMLINK+="dri/intel-gpu"

    # Allow unprivileged video-group tools (dont-sleep) to toggle HDMI-A-2
    # between "off" and "detect" without sudo to silence standby HPD flaps.
    ACTION=="add|change", SUBSYSTEM=="drm", KERNEL=="card*-HDMI-A-2", KERNELS=="0000:03:00.0", RUN+="${pkgs.coreutils}/bin/chown :video /sys%p/status", RUN+="${pkgs.coreutils}/bin/chmod 0664 /sys%p/status"

    # Both displays (HP Z43 on HDMI-A-3, Smart TV on HDMI-A-2) are connected to
    # the Arc B580. Keep the AMD Cezanne iGPU out of logind's seat so cosmic-comp
    # never opens it or allocates cross-GPU buffers.
    SUBSYSTEM=="drm", KERNEL=="card*", KERNELS=="0000:0e:00.0", TAG-="seat", TAG-="master-of-seat", ENV{ID_SEAT}=""

    # Disable PCIe runtime PM and D3cold on the Arc B580 (GPU, HDMI audio, and
    # internal PCIe switch ports). xe has no runpm module param; leaving these
    # on "auto" lets DPMS screen-off drop the card into D3 and flap HDMI HPD.
    ACTION=="add|bind", SUBSYSTEM=="pci", KERNEL=="0000:01:00.0|0000:02:01.0|0000:02:02.0|0000:03:00.0|0000:04:00.0", TEST=="power/control", ATTR{power/control}="on"
    ACTION=="add|bind", SUBSYSTEM=="pci", KERNEL=="0000:01:00.0|0000:02:01.0|0000:02:02.0|0000:03:00.0|0000:04:00.0", TEST=="d3cold_allowed", ATTR{d3cold_allowed}="0"
  '';

  # Backstop for the Arc B580 udev rules above: xe and snd_hda_intel can
  # re-enable runtime PM ("auto") during late driver bind.
  systemd.services.arc-b580-disable-runpm = {
    description = "Disable PCIe runtime PM and D3cold on Intel Arc B580";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-udev-settle.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      for dev in 0000:01:00.0 0000:02:01.0 0000:02:02.0 0000:03:00.0 0000:04:00.0; do
        sys="/sys/bus/pci/devices/$dev"
        if [ -w "$sys/power/control" ]; then
          printf 'on' > "$sys/power/control"
        fi
        if [ -w "$sys/d3cold_allowed" ]; then
          printf '0' > "$sys/d3cold_allowed"
        fi
      done
      for status in /sys/bus/pci/devices/0000:03:00.0/drm/card*/card*-HDMI-A-2/status; do
        if [ -e "$status" ]; then
          ${pkgs.coreutils}/bin/chown :video "$status"
          ${pkgs.coreutils}/bin/chmod 0664 "$status"
        fi
      done
    '';
  };

  imports = [
    # Load hardware specific configuration.
    ./hardware

    # ACPI Daemon
    ../../system/config/services/acpid

    # CPU specific configuration.
    ../../system/config/virtualisation/cpu/amd.nix

    # GPU specific configuration (Intel Arc B580 only; AMD iGPU untagged from seat).
    ../../system/config/video/intel

    # Enable DisplayLink USB dock support (EVDI + dlm service)
    #../../system/config/video/displaylink

    # Load system standard-operating-environment.
    ../../system/soe

    # Binary caches (the declarative `cachix use`); add caches in upstreams.json.
    ../../system/config/services/nix-cache/client.nix

    # System configuration
    ../../system/config/audio
    ../../system/config/bluetooth
    ../../system/config/disk/gparted
    ../../system/config/fonts
    ../../system/config/power
    ../../system/config/printing
    ../../system/config/services

    # Storage
    ../../system/config/storage/zfs

    # Theme
    ../../system/config/theme/stylix

    # Desktop
    ../../system/config/hardware/desktop
    ../../system/config/network/wireless
    ../../system/config/services/upower

    # Networking
    ../../system/config/network/hosts.nix

    # Desktop Environment
    ../../system/config/desktop-environment/cosmic.nix

    # Login Manager
    ../../system/config/desktop-environment/greetd.nix

    # Tailscale
    ../../system/config/services/tailscale

    # Desktop Applications and Services
    ../../system/config/programs/1password
    ../../system/config/services/clamav-notify
    ../../system/config/services/trezor

    # VMware virtualisation and Docker Container Host.
    ../../system/config/virtualisation/docker
    #../../system/config/virtualisation/host/vmware

    # QEMU/KVM Virtualisation
    ../../system/config/virtualisation/host/qemu

    # Games
    ../../system/config/games

    # JONS-only: Beyond All Reason launcher pinned to the Arc B580.
    ./beyond-all-reason-arc.nix

    # Virtual Desktop
    ../../system/config/services/wayvnc

    # Netconsole Receiver for remote kernel boot logs
    ../../system/config/debug/netconsole/server.nix
  ];

  # Netconsole Receiver for remote kernel boot logs
  debug.netconsole.server = {
    enable = true;
    port = 6666;
    logFile = "/var/log/netconsole.log";
  };

  # Prevent automatic unattended reboots on JONS; stage boot generation instead.
  system.autoUpgrade.allowReboot = false;
}
