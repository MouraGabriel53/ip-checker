# IP Checker

Varre a rede toda, mostra quais IPs fixos estão livres e quem usa cada equipamento. Rails 8 com SQLite, em um servidor só.

## Instalar na VM do Proxmox

1. Crie uma VM com **Ubuntu 24.04 ou 26.04** (Server ou Desktop, 64 bits). 1 vCPU, 2 GB de RAM e 10 GB de disco bastam.
2. Na placa de rede da VM, escolha a bridge ligada à rede local, como 192.168.0.0/24 (normalmente `vmbr0`). Não use NAT: ARP não atravessa roteador, e a varredura não veria nada.
3. Dê um IP fixo à VM durante a instalação do Ubuntu: endereço `192.168.0.X/24`, gateway `192.168.0.1`. Antes, confirme que o IP está livre, por exemplo com `sudo arping 192.168.0.X` de outra máquina da rede.
4. Copie o pacote para a VM e instale:

   ```bash
   scp ip-checker_*_amd64.deb usuario@192.168.0.X:
   ssh usuario@192.168.0.X
   sudo apt install ./ip-checker_*_amd64.deb
   ```

O instalador descobre a placa, a sub-rede e o gateway, gera a senha de Configurações e mostra o endereço no final. A primeira varredura roda em segundos. Para ver o endereço e a senha de novo, rode `sudo ip-checker`.

O painel sobe junto com a VM e volta sozinho em 5 segundos se cair. No Ubuntu Desktop, o IP Checker também aparece no menu de aplicativos.

Se a VM já tinha o IP Checker instalado pelo `install.sh`, instale o pacote por cima: banco, senha e configuração continuam, e o código antigo fica guardado em `/opt/ip-checker.antes-do-deb-DATA`.

## Conferir se está enxergando a rede

```bash
sudo arp-scan --interface=NOME_DA_PLACA 192.168.0.1-192.168.0.254
sudo journalctl -u ip-checker@scan -n 30
```

- **Nada responde:** a VM está em NAT, na bridge errada ou em outra VLAN.
- **Todos os IPs respondem com o mesmo MAC:** algum roteador está fazendo proxy ARP. Desligue essa opção nele.
- **Vários aparelhos com o mesmo MAC:** estão atrás de um repetidor Wi-Fi. O painel os trata como um aparelho só.

## Primeiro uso

1. Abra "Sem dono" e cadastre cada equipamento, começando pelo IP da própria VM.
2. Em "A classificar", diga o que é cada aparelho que o sistema não reconheceu. PCs e celulares da Zona DHCP não aparecem na lista inicial; para conferir um deles, busque pelo IP ou MAC.
3. Em "Configurações", confira a faixa de IP, informe o servidor SMTP (nome DNS, como `mail.suaempresa.com.br`, ou IP) e os e-mails e use "Testar", que envia com o que está na tela sem gravar, e depois "Salvar". O envio usa SMTP; IMAP só lê mensagens. O nome é resolvido pelo DNS da VM; se ele só existe na rede interna, a VM precisa usar o DNS interno. Prefira o nome ao IP: ele continua valendo se o IP do servidor mudar e é o que o certificado costuma trazer. Se o servidor local usa certificado próprio, desmarque a verificação.
4. No roteador, faça o DHCP automático começar em 192.168.0.101. Se ele distribuir IPs abaixo disso, pode entregar um que já está fixo.

## Varrer na hora

A rede é varrida a cada 5 minutos, e a lista aberta no navegador se atualiza sozinha a cada 1 minuto. "Visto" conta o tempo desde a varredura em que o aparelho respondeu; em verde, os que responderam à última. Para não esperar, use "Varrer agora" no painel ou `sudo systemctl start ip-checker@scan` no servidor.

## O que gera aviso

| Onde | Sem dono | PC ou celular | Não reconhecido |
| --- | --- | --- | --- |
| Zona Fixa | Avisa | Avisa, porque ocupa um IP fixo | Avisa |
| Zona DHCP (o resto) | Avisa se for equipamento ou VM | Não avisa | Fica em "A classificar" e entra no resumo diário |

O tipo é um palpite pelo MAC (`app/models/device_kind.rb`). A sua correção fica ligada ao MAC, então continua valendo quando o IP muda.

Na Zona DHCP, um IP sem cadastro sai da lista 7 dias depois da última resposta, ou assim que o aparelho aparece em outro IP.

## Configuração

Servidor de e-mail, destinatários, notificações e faixa de IP ficam em "Configurações", no painel. Mudar a faixa não apaga cadastro nem histórico.

Placa de rede, sub-rede, gateway e senha de Configurações ficam em `/etc/ip-checker.env`. Depois de mudar, rode `sudo systemctl restart ip-checker-web`.

Para mudar o horário do resumo, rode `sudo systemctl edit --full ip-checker-summary.timer`. A sua versão continua valendo depois de atualizar.

## Atualizar e fazer backup

Para atualizar, instale o `.deb` novo com o mesmo comando da instalação. Banco e configuração são mantidos.

Para remover, use `sudo apt remove ip-checker`. Banco e senha ficam no servidor, mesmo com `purge`; o comando para apagá-los aparece no final.

Para copiar o banco com o sistema ligado:

```bash
sudo apt install sqlite3
sudo sqlite3 /var/lib/ip-checker/production.sqlite3 ".backup '/root/ip-checker-backup.sqlite3'"
```

Guarde também o `/etc/ip-checker.env`: sem o `SECRET_KEY_BASE` dele, a senha do SMTP precisa ser digitada de novo.

## Onde fica cada responsabilidade

| Arquivo | Faz o quê |
| --- | --- |
| `app/models/arp_scanner.rb` | Pergunta à rede quem responde. Não conhece o banco. |
| `app/models/device_kind.rb` | Palpite do tipo pelo MAC e pelo fabricante. |
| `app/models/findings.rb` | Separa os IPs por situação, para a tela e os e-mails usarem a mesma conta. |
| `app/models/ip_address.rb` | Regras de um IP: situação, cadastro, liberação, MAC diferente. |
| `app/models/network_monitor.rb` | Junta os dois e decide quando avisar. |
| `deploy/*.timer` | Quando rodar. O systemd já faz isso, então não há fila nem worker. |

Só a tarefa de varredura recebe a permissão de enviar ARP (`CAP_NET_RAW`). O painel roda sem ela: o botão "Varrer agora" só cria um arquivo, e o systemd (`deploy/ip-checker-scan.path`) inicia a tarefa.

## Limites conhecidos

- Só funciona em rede /24 (máscara 255.255.255.0), e a varredura não alcança outra sub-rede.
- "Livre" quer dizer sem cadastro e nunca visto. Um equipamento desligado desde a instalação ainda não apareceu.
- A lista e o cadastro não pedem senha: quem alcança a rede pode ver e mudar os registros. Só Configurações pede, e a senha é uma só. O histórico diz o que mudou, não quem mudou.
- Para mudar o servidor ou o usuário do e-mail, é preciso digitar a senha dele de novo. Assim ninguém desvia a senha salva para outro servidor.
- O painel usa HTTP. Use dentro da rede ou pela VPN, e não o exponha na internet.
- A varredura não enxerga quem está em casa pela VPN, só a rede local.

- O ARP não diz se um IP foi fixado na mão ou veio do DHCP. Um PC fixado na mão na Zona DHCP não gera aviso; só aparece se causar conflito.
- Celular usa MAC aleatório, e VMs de um Proxmox com prefixo de MAC trocado ou antigo também podem usar. Se faltar uma VM na lista, busque pelo IP ou MAC dela e corrija o tipo pelo menu da linha.

## Gerar o pacote

`packaging/build-deb.sh` cria o `.deb` em `dist/` a partir do último commit. Precisa só de git e Docker. A versão é a data do commit, então um pacote mais novo sempre atualiza o anterior.

As gems vão compiladas para o Ruby do Ubuntu 24.04 (3.2) e do 26.04 (3.3). Em outra versão, o `apt` recusa a instalação.

## Testes

`bundle install && bin/rails test`
