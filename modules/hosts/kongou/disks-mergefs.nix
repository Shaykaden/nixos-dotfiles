{
  flake.nixosModules.disks-mergefs =
    { pkgs, ... }:
    {
      system.fsPackages = [ pkgs.mergerfs ];

      fileSystems."/mnt/disk1" = {
        device = "/dev/disk/by-uuid/2be14a32-e7a4-4bc9-9b07-aac8dd3ef89e";
        fsType = "xfs";
        options = [
          "noatime"
        ];
      };

      # minfreespace par branche (=RW,500G) : chaque disque a son propre seuil
      fileSystems."/mnt/data" = {
        device = "/mnt/disk1=RW,500G";
        fsType = "fuse.mergerfs";
        depends = [ "/mnt/disk1" ];
        options = [
          "allow_other"
          "use_ino"
          "xattr=passthrough"
          "category.create=msppfrd"
          "func.getattr=newest"
          "moveonenospc=true"
          "fsname=mergerfs"
        ];
      };
    };
}
