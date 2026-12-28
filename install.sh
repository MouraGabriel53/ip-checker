#!/usr/bin/env bash
# Instala ou atualiza o IP Checker no Ubuntu 24.04. Uso: sudo ./install.sh
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "Rode com sudo."; exit 1; }
if dpkg-query -W -f='${Status}' ip-checker 2>/dev/null | grep -q " installed$"; then
  echo "O IP Checker já está instalado pelo pacote .deb. Para atualizar, instale o .deb novo."
  exit 1
fi
cd "$(dirname "$(readlink -f "$0")")"
APP=/opt/ip-checker

echo "1/4 Instalando pacotes"
apt-get update -qq
apt-get install -y -qq ruby-full ruby-bundler build-essential libyaml-dev libsqlite3-dev pkg-config arp-scan iproute2 openssl >/dev/null

echo "2/4 Copiando o app para $APP"
mkdir -p "$APP"
cp -r . "$APP/"

echo "3/4 Instalando as gems (alguns minutos na primeira vez)"
cd "$APP"
bundle config set --local deployment true
bundle config set --local without development:test
bundle install --quiet
bundle exec env RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 rake assets:precompile >/dev/null 2>&1

echo "4/4 Preparando o banco e ligando os serviços"
cp deploy/*.service deploy/*.timer deploy/*.path /etc/systemd/system/
install -m 755 deploy/ip-checker /usr/local/bin/ip-checker
deploy/configure.sh
