# Copy from : https://kiriwalawren.github.io/nixflix/examples/vpn-port-forwarding/
# ProtonVPN ne prête le port NAT-PMP que 60 s : on le renouvelle toutes les 45 s
# et on pousse le nouveau port à qBittorrent.
{
  flake.nixosModules.qbittorrent-protonvpn-dynamic-port =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      qb = config.nixflix.torrentClients.qbittorrent;
      ns = qb.vpn.namespace;
      api = "http://${qb.connectionAddress}:${toString qb.webuiPort}";
      # passerelle NAT-PMP, toujours 10.2.0.1 chez Proton
      gateway = "10.2.0.1";
    in
    {
      systemd.services.qbittorrent-protonvpn-port-forward =
        lib.mkIf (config.nixflix.vpn.enable && qb.vpn.enable)
          {
            description = "ProtonVPN NAT-PMP port renewal for qBittorrent";
            after = [
              "${ns}.service"
              "qbittorrent.service"
            ];
            requires = [
              "${ns}.service"
              "qbittorrent.service"
            ];
            partOf = [ "qbittorrent.service" ];
            wantedBy = [ "multi-user.target" ];

            path = with pkgs; [
              curl
              jq
              gawk
              iproute2
              libnatpmp
            ];

            serviceConfig = {
              Type = "simple";
              Restart = "on-failure";
              RestartSec = "5s";
            };

            script = ''
              api=${api}

              until curl -sf -o /dev/null "$api/api/v2/app/version"; do sleep 2; done

              while true; do
                mapped=$(ip netns exec ${ns} natpmpc -a 1 0 udp 60 -g ${gateway} \
                  | awk '/Mapped public port/ {print $4}')
                ip netns exec ${ns} natpmpc -a 1 0 tcp 60 -g ${gateway} > /dev/null

                if [ -z "$mapped" ]; then
                  echo "NAT-PMP : aucun port obtenu, tunnel coupé ?" >&2
                  sleep 5
                  continue
                fi

                current=$(curl -sf "$api/api/v2/app/preferences" | jq -r '.listen_port')

                if [ "$mapped" != "$current" ]; then
                  if curl -sf -o /dev/null --data "json={\"listen_port\":$mapped}" \
                    "$api/api/v2/app/setPreferences"; then
                    curl -sf -o /dev/null --data "hashes=all" \
                      "$api/api/v2/torrents/reannounce"
                    echo "port $current -> $mapped"
                  else
                    echo "setPreferences a échoué pour le port $mapped" >&2
                    sleep 15
                    continue
                  fi
                fi

                sleep 45
              done
            '';
          };
    };
}
