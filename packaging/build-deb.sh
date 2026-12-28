#!/usr/bin/env bash
# Gera dist/ip-checker_VERSAO_amd64.deb a partir do último commit. Precisa só de git e Docker.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."

# Só o que está no git entra no pacote: banco, senha e configuração locais ficam de fora.
[ -z "$(git status --porcelain)" ] || echo "ATENÇÃO: há mudanças sem commit, e elas não entram no pacote."
version=$(TZ=UTC git log -1 --date=format-local:%Y.%m.%d.%H%M --format=%cd)

mkdir -p dist
git archive HEAD | docker build --quiet --platform linux/amd64 --file packaging/Dockerfile \
  --build-arg VERSION="$version" --output type=local,dest=dist - >/dev/null
echo "dist/ip-checker_${version}_amd64.deb"
