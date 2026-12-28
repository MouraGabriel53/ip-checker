#!/usr/bin/env bash
# Instala ou atualiza o IP Checker no Ubuntu 24.04. Uso: sudo ./install.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo."; exit 1; }
cd "$(dirname "$(readlink -f "$0")")"
APP=/opt/ip-checker
DATA=/var/lib/ip-checker
CONFIG=/etc/ip-checker.env

echo "1/4 Instalando pacotes"
apt-get update -qq
apt-get install -y -qq ruby-full ruby-bundler build-essential libyaml-dev libsqlite3-dev pkg-config arp-scan iproute2 openssl >/dev/null

echo "2/4 Copiando o app para $APP"
id ipchecker >/dev/null 2>&1 || useradd --system --home-dir "$DATA" --shell /usr/sbin/nologin ipchecker
install -d -o ipchecker -g ipchecker -m 750 "$DATA"
mkdir -p "$APP"
cp -r . "$APP/"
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

# Senha do painel (qualquer nome de usuário serve)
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

echo "3/4 Instalando as gems e preparando o banco (alguns minutos na primeira vez)"
cd "$APP"
bundle config set --local deployment true
bundle config set --local without development:test
bundle install --quiet
as_app() { ( set -a; while IFS='=' read -r k v; do [[ $k =~ ^[A-Z_]+$ ]] && export "$k=$v"; done < "$CONFIG"; exec setpriv --reuid ipchecker --regid ipchecker --init-groups env HOME="$DATA" "$@" ); }
bundle exec env RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 rake assets:precompile >/dev/null 2>&1
chown -R ipchecker:ipchecker tmp log
as_app bundle exec rake db:prepare

echo "4/4 Ligando os serviços"
cp deploy/*.service deploy/*.timer deploy/*.path /etc/systemd/system/
systemctl daemon-reload
systemctl enable --quiet ip-checker-web.service ip-checker-scan.timer ip-checker-scan.path ip-checker-summary.timer
systemctl restart ip-checker-web.service ip-checker-scan.timer ip-checker-scan.path ip-checker-summary.timer

echo
echo "Pronto. Painel: $(sed -n 's/^PANEL_URL=//p' "$CONFIG")"
echo "Senha: $(sed -n 's/^PANEL_PASSWORD=//p' "$CONFIG") (o usuário pode ser qualquer um)"
echo "Para receber os avisos, abra Configurações no menu do painel."
