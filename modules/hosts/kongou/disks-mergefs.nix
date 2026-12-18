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

      fileSystems."/mnt/disk2" = {
        device = "/dev/disk/by-uuid/167344ed-63cb-4460-8fe9-d167b537b662";
        fsType = "xfs";
        options = [
          "noatime"
        ];
      };

      fileSystems."/mnt/disk3" = {
        device = "/dev/disk/by-uuid/0e897dee-0d6e-4691-a4ac-b52738ab6a35";
        fsType = "xfs";
        options = [
          "noatime"
        ];
      };

      fileSystems."/mnt/disk4" = {
        device = "/dev/disk/by-uuid/f5a29591-71de-41aa-b54b-12532cd40382";
        fsType = "xfs";
        options = [
          "noatime"
        ];
      };

      # minfreespace par branche (=RW,500G) : chaque disque a son propre seuil
      fileSystems."/mnt/data" = {
        device = "/mnt/disk1=RW,500G:/mnt/disk2=RW,200G:/mnt/disk3=RW,550G:/mnt/disk4=RW,730G";
        fsType = "fuse.mergerfs";
        depends = [ "/mnt/disk1" "/mnt/disk2" "/mnt/disk3" "/mnt/disk4" ];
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
