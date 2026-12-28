#!/usr/bin/env bash
# Parte comum ao .deb e ao install.sh: usuário, configuração, banco e serviços.
set -euo pipefail

APP=/opt/ip-checker
DATA=/var/lib/ip-checker
CONFIG=/etc/ip-checker.env

id ipchecker >/dev/null 2>&1 || useradd --system --home-dir "$DATA" --shell /usr/sbin/nologin ipchecker
install -d -o ipchecker -g ipchecker -m 750 "$DATA"
mkdir -p "$APP/tmp" "$APP/log"
chown -R ipchecker:ipchecker "$APP/tmp" "$APP/log"

if [ ! -f "$CONFIG" ]; then
  iface=$(ip -4 route show default | awk '{for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit }}')
  gateway=$(ip -4 route show default | awk '{for (i = 1; i < NF; i++) if ($i == "via") { print $(i + 1); exit }}')
  cidr=$(ip -4 -o addr show dev "$iface" scope global | awk '{ print $4; exit }')
  address=${cidr%/*}
  [ -n "$address" ] || { echo "Não achei a placa de rede com rota padrão."; exit 1; }
  [ "${cidr#*/}" = 24 ] || echo "ATENÇÃO: a rede é $cidr, e não /24. Confira SUBNET_PREFIX em $CONFIG."
  umask 077
  cat > "$CONFIG" <<CONF
RAILS_ENV=production
DATABASE_PATH=$DATA/production.sqlite3
SECRET_KEY_BASE=$(openssl rand -hex 64)
PORT=3000

# Senha da tela Configurações (qualquer nome de usuário serve). O resto do painel é aberto.
PANEL_PASSWORD=$(openssl rand -hex 6)
PANEL_URL=http://$address:3000

# Rede. A faixa de IPs é editada no painel, em Configurações.
SCAN_INTERFACE=$iface
GATEWAY_IP=$gateway
SUBNET_PREFIX=${address%.*}
TIME_ZONE=America/Sao_Paulo

CONF
  chmod 600 "$CONFIG"
  umask 022
fi

cd "$APP"
as_app() { ( set -a; while IFS='=' read -r k v; do [[ $k =~ ^[A-Z_]+$ ]] && export "$k=$v"; done < "$CONFIG"; exec setpriv --reuid ipchecker --regid ipchecker --init-groups env HOME="$DATA" "$@" ); }
as_app bundle exec rake db:prepare

systemctl daemon-reload
systemctl enable --quiet ip-checker-web.service ip-checker-scan.timer ip-checker-scan.path ip-checker-summary.timer
systemctl restart ip-checker-web.service ip-checker-scan.timer ip-checker-scan.path ip-checker-summary.timer

echo
ip-checker
echo "Para ver o endereço e a senha de novo: sudo ip-checker"
echo "Para receber os avisos, abra Configurações no menu do painel."
