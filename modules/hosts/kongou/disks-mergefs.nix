{ pkgs, ... }: {
  flake.nixosModules.disks-mergefs = { ... }: {
    system.fsPackages = [ pkgs.mergerfs ];

    fileSystems."/mnt/disk1" = {
      device = "/dev/disk/by-uuid/2be14a32-e7a4-4bc9-9b07-aac8dd3ef89e";
      fsType = "xfs";
      options = [
        "noatime"
      ];
    };

    fileSystems."/mnt/data" = {
      device = "/mnt/disk1";
      fsType = "fuse.mergerfs";
      depends = [ "/mnt/disk1" ];
      options = [
        "allow_other"
        "use_ino"
        "xattr=passthrough"
        "category.create=msppfrd"
        "func.getattr=newest"
        "moveonenospc=true"
        "minfreespace=500G"
        "fsname=mergerfs"
      ];
    };
  };
}
