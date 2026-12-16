{
  self,
  inputs,
  ...
}:
let
  gem = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit self; };
    modules = [ ./_configuration.nix ];
  };

  # VM de test de l'ISO (QEMU) : même configuration que l'ISO, plus le
  # `vmVariant` de nixpkgs. L'ISO est montée en CD-ROM bootable ; le disque
  # système de 10 Go et les deux disques vierges de 5 Go sont créés au
  # premier lancement dans le répertoire courant, d'où
  # `cd vm/ && nix run ..#gemVm` (même principe que `./nixos.qcow2` du
  # module qemu-vm standard).
  gemVm = gem.extendModules {
    modules = [
      (
        { config, lib, ... }:
        {
          virtualisation.vmVariant = {
            virtualisation = {
              memorySize = 4096;
              cores = 4;
              graphics = true;
              diskImage = "./gem-system.qcow2";
              diskSize = 10240;
              emptyDiskImages = [
                5120
                5120
              ];

              # Boot par l'ISO : ni kernel direct, ni bootloader.
              useBootLoader = false;
              directBoot.enable = false;
              useEFIBoot = false;

              # Ordre de boot : disque système (bootindex 1) puis CD-ROM
              # (bootindex 2). Au premier lancement le disque est vierge et
              # le firmware bascule sur le CD (l'installeur) ; après
              # installation, « redémarrer » amorce GRUB depuis le disque.
              qemu.drives = lib.mkForce [
                {
                  name = "root";
                  file = "\"$NIX_DISK_IMAGE\"";
                  driveExtraOpts.cache = "writeback";
                  driveExtraOpts.werror = "report";
                  deviceExtraOpts = {
                    bootindex = "1";
                    serial = "root";
                  };
                }
                {
                  file = "$(pwd)/empty0.qcow2";
                  driveExtraOpts.werror = "report";
                }
                {
                  file = "$(pwd)/empty1.qcow2";
                  driveExtraOpts.werror = "report";
                }
              ];
              qemu.options = [
                "-drive file=${config.system.build.isoImage}/iso/${config.image.fileName},if=none,id=cd0,media=cdrom,readonly=on"
                "-device ide-cd,bus=ide.0,drive=cd0,bootindex=2"
                "-virtfs local,path=/home/phos/.config/sops/age,mount_tag=agekey,security_model=none,readonly=on"
              ];
            };
          };

          # Le layout ext4 par défaut du module qemu-vm n'a pas de sens pour
          # tester l'ISO : on garde le layout ISO (root tmpfs, /iso, overlay).
          fileSystems = config.lib.isoFileSystems;
        }
      )
    ];
  };

  vm = gemVm.config.system.build.vm;
in
{
  flake.nixosConfigurations.gem = gem;
  flake.nixosConfigurations.gemVm = gemVm;

  # `nix run ..#gemVm` dans le dossier vm/.
  flake.apps.x86_64-linux.gemVm = {
    type = "app";
    program = "${vm}/bin/${vm.meta.mainProgram}";
  };
}
