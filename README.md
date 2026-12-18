# Lustre Development Environment

This project aims to setup a development environment of Lustre with MicroVMs usage.

Cluster Lustre de teste local em MicroVMs (via **ltvm**): um playbook Ansible
sobe o server `co1-srv` (MGS + MDS + 12 OSTs), monta o client `co1-cli`,
configura pools e quotas, cria a árvore `/ibira` (espelho da produção) e deixa
um usuário com Docker instalado no client.

## Estrutura

| Arquivo | Papel |
|---|---|
| `setup-lustre-cluster.yml` | Playbook principal (hosts: localhost, connection: local) |
| `roles/lustre_pools_quotas/` | Role que cria pools (`lctl pool_new/pool_add`) e liga quota (`lctl conf_param`). Detalhes em `roles/lustre_pools_quotas/README.md` |
| `roles/lustre_pools_quotas/defaults/main.yml` | Topologia de pools, OSTs e quota (edite aqui para mudar) |
| `ibira-replicate.sh` | Replica a árvore `/ibira` no client (link `/ibira -> /mnt/lustre`, diretórios de projeto, beamlines). Roda como root no client; o playbook copia e executa este script via ssh |
| `.env` | Credenciais do usuário criado no client (`LUSTRE_USER`, `LUSTRE_PASS`); ignorado pelo Git |
| `.gitignore` | Ignora `.env`, `.hermes`, `.agents`, `skills-lock.json` |

## Pré-requisitos

- **ltvm** instalado, com o usuário no grupo `ltvm`:
  <https://github.com/lustre-tools/lustre-test-vms.git>

  ```bash
  git clone https://github.com/lustre-tools/lustre-test-vms.git
  cd lustre-test-vms
  ./ltvm install
  ltvm doctor
  ```

- `ansible-playbook` (ansible-core) instalado no host.
- `.env` no diretório do projeto com `LUSTRE_USER` e `LUSTRE_PASS`:

  ```bash
  LUSTRE_USER=seu_usuario
  LUSTRE_PASS=sua_senha
  ```

- Entradas de ssh para as VMs (`co1-srv`, `co1-cli` em `~/.ssh/config` ou em
  `/etc/hosts`); o próprio playbook descobre os IPs com `ltvm list` e tenta
  registrá-los em `/etc/hosts`.

## Como usar

> **Atenção: o playbook precisa ser executado com `sudo`.**

```bash
cd ~/"CNPEM Backup"/workspace/micro_cluster_lustre

set -a && source .env && set +a

sudo --preserve-env=LUSTRE_USER,LUSTRE_PASS ansible-playbook setup-lustre-cluster.yml
```

O `--preserve-env=LUSTRE_USER,LUSTRE_PASS` é necessário para que as variáveis
do `.env` atravessem o `sudo` — o playbook tem um `assert` que aborta se elas
não estiverem definidas.

### Rodar só pools e quotas

```bash
set -a && source .env && set +a
sudo --preserve-env=LUSTRE_USER,LUSTRE_PASS ansible-playbook setup-lustre-cluster.yml --tags pools_quotas
```

**Cuidado:** o playbook completo executa `ltvm llumount` + `ltvm llmount` no
server, o que **re-formata o filesystem e apaga a árvore `/ibira`**. Use a tag
`pools_quotas` quando quiser apenas criar/ajustar pools e quota sem mexer no
conteúdo.

## Caso precise ligar as MicroVMs novamente.

```bash
# Inicia as MicroVMs
sudo ltvm start co1-srv co1-cli

# Monta o servidor Lustre.
ltvm llmount co1-srv

# Monta os módulos client-only
ssh <nome-de-usuario>@co1-cli 'modprobe lustre; modprobe lnet; lctl network up; mkdir -p /mnt/lustre; mount -t lustre 192.168.100.134@tcp:/lustre /mnt/lustre'

# Cria as quotas
sudo ansible-playbook setup-lustre-cluster.yml --tags pools_quotas
```

## O que o playbook faz

1. **Preparação do host** — remove PID files stale das VMs
   (`/opt/qemu-vms/sockets/*.pid`, necessário após stop/start) e consulta
   `ltvm list`.
2. **Criação das VMs (se não existirem)**:
   - `co1-srv`: `rocky9`, 2 vCPU, 4 GiB, 1 MDT, 12 OSTs de 1G;
   - `co1-cli`: `rocky9`, 2 vCPU, 2 GiB, root 20G.
   Espera o ssh responder em ambas.
3. **Rede** — descobre os IPs via `ltvm list` e registra `co1-srv`/`co1-cli`
   em `/etc/hosts`.
4. **Server** — `ltvm llumount` (best-effort) e `ltvm llmount` (MGS + MDS +
   12 OSTs).
5. **Client** — carrega os módulos (`lustre`, `lnet`), sobe a rede (`lctl
   network up`) e monta `{{ server_ip }}@tcp:/lustre` (IP descoberto via
   `ltvm list`) em `/mnt/lustre`.
6. **Pools e quotas** (role `lustre_pools_quotas`) — cria `lustre.disk` (12
   OSTs: OST0000–OST000b) e `lustre.lnbr` (OST0008–OST000b), liga quota
   `usrgrp` no MDT e em cada OST, e confere com `lfs quota -q -p 0`.
7. **Árvore `/ibira`** — copia `ibira-replicate.sh` para o client e executa
   como root: cria o symlink `/ibira -> /mnt/lustre`, os projetos 101/102/103
   (`lnbio`, `lnbr`, `lnnano`), beamlines (IDs 1–17), extensões (18–39) e os
   diretórios sem projeto (ID 0).
8. **Usuário e Docker** — cria o usuário de `LUSTRE_USER`/`LUSTRE_PASS` no
   client (em grupo `wheel`) e instala/habilita o Docker CE, adicionando o
   usuário ao grupo `docker`.
9. **Verificação final** — imprime `lfs project`, `lfs pool_list lustre`,
   `lfs df /mnt/lustre`.

## Personalização

- **Pools, OSTs e quota**: edite
  `roles/lustre_pools_quotas/defaults/main.yml`
  (`lustre_pools`, `lustre_mdt_targets`, `lustre_ost_targets`,
  `lustre_quota_types`, `lustre_mount_point`). No mapa `lustre_pools`, a chave
  é o nome completo (`lustre.disk`) e as OSTs vão sem prefixo e sem `_UUID`
  (`OST0000`); o task monta `OST0000_UUID` na hora.
- **Nomes/IPs/mount point**: variáveis no topo de
  `setup-lustre-cluster.yml` (`server_name`, `client_name`, `mount_point`,
  `ibira_link`, `ssh_opts`).
- **Árvore `/ibira`**: edite `ibira-replicate.sh` (roda como root no client; se
  rodar na mão, use `sudo bash ibira-replicate.sh`).

## Notas

- O playbook é **idempotente**: VMs existentes não são recriadas, pools já
  existentes são pulados e a quota é reaplicada (operação inofensiva). As
  etapas de mount/llmount e o `ibira-replicate.sh` são reexecutadas a cada run.
- O playbook representa o estado inicial do cluster de teste; para conferir o
  estado das VMs a qualquer momento use `ltvm list` (e `ltvm doctor` para
  checar o host).
- Detalhes da role de pools/quotas: `roles/lustre_pools_quotas/README.md`.

