{
  lib,
  pkgs,
  ...
}:
let
  zfsPoolNames = [
    "zpool"
  ];

  zfsUserPackage = pkgs.zfs;
  zfsModuleAttr = zfsUserPackage.kernelModuleAttribute;

  # Automatically select the newest mainline kernel from nixpkgs whose ZFS
  # kernel module is not marked broken, so flake updates do not fail whenever
  # linuxPackages_latest moves ahead of OpenZFS support.
  zfsCompatibleKernelPackages = lib.filterAttrs (
    name: kernelPackages:
    (builtins.match "linux_[0-9]+_[0-9]+" name) != null
    && (
      let
        compat = builtins.tryEval (
          kernelPackages ? ${zfsModuleAttr} && !(kernelPackages.${zfsModuleAttr}.meta.broken or true)
        );
      in
      compat.success && compat.value
    )
  ) pkgs.linuxKernel.packages;

  latestZfsKernelPackages =
    if zfsCompatibleKernelPackages == { } then
      pkgs.linuxPackages
    else
      lib.last (
        lib.sort (a: b: lib.versionOlder a.kernel.version b.kernel.version) (
          builtins.attrValues zfsCompatibleKernelPackages
        )
      );
in
{
  boot = {
    kernelPackages = latestZfsKernelPackages;

    kernelParams = [
      # 32 GiB ARC cap (32 * 1024^3 bytes).
      "zfs.zfs_arc_max=34359738368"

      # arc_dnode_limit defaults to 10% of arc_max (~3.2 GiB at 32 GiB ARC),
      # which stays close to this pool's ~2.1 GB+ dnode working set and can
      # cause arc_prune to spin trying to evict pinned inodes. 50% raises the
      # dnode ceiling without growing total ARC.
      "zfs.zfs_arc_dnode_limit_percent=50"
    ];
    zfs = {
      requestEncryptionCredentials = true;

      package = zfsUserPackage;
      #package = pkgs.zfs_unstable; # Experimental

      # ZFS auto-import pools.
      extraPools = zfsPoolNames;

      devNodes = "/dev/disk/by-partuuid";

      unsafeAllowHibernation = false;
    };
  };

  services = {
    zfs = {
      autoScrub = {
        enable = true;
        pools = zfsPoolNames;
      };
    };

    # Sanoid for automated ZFS snapshots and replication
    sanoid = {
      enable = false;

      settings = {
        # Global template for snapshot policies
        template_default = {
          frequently = 0;
          hourly = 24;
          daily = 7;
          monthly = 12;
          yearly = 1;
          autosnap = "yes";
          autoprune = "yes";
        };

        # Template for shared storage with more frequent snapshots
        template_shared = {
          frequently = 4; # Every 15 minutes
          hourly = 24;
          daily = 7;
          monthly = 12;
          yearly = 1;
          autosnap = "yes";
          autoprune = "yes";
        };

        # Shared storage dataset configuration
        "zpool/shared-storage" = {
          use_template = "template_shared";
          recursive = "yes";
        };
      };
    };
  };

  systemd = {
    services = {
      zfs-mount = {
        # Disable the zfs-mount service (for native ZFS mounts)
        # Enable the zfs-mount service (for legacy ZFS mounts)
        enable = true;
      };
    };
  };

}
