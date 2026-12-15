# VM de test de l'ISO GemOS

Dossier de travail de la VM (`nixosConfigurations.gemVm`, définie dans
`modules/iso/gemOS.nix`). Les images disque sont créées ici au premier lancement.

    cd vm && nix run ..#gemVm

Disques :

- `gem-system.qcow2` — 10 Go, disque système (bootindex 2)
- `empty0.qcow2`, `empty1.qcow2` — 5 Go chacun, disques vierges
- l'ISO GemOS est montée en CD-ROM bootable (bootindex 1)

Pour repartir de zéro : supprimer les `*.qcow2` de ce dossier.
