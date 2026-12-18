# lustre_pools_quotas

Configura pools e quotas no server Lustre via ssh. Cobre as antigas
seções 4 e 5 do `setup-lustre-cluster.yml`.

## O que faz

1. **Sanidade** — confere que o server responde e tem Lustre ativo (`lctl dl`)
2. **Pools** — cria cada pool de `lustre_pools` (`lctl pool_new`) e adiciona
   as OSTs (`lctl pool_add`); pools já existentes são pulados
3. **Quota** — `lctl conf_param <target>.quota_slave.enabled=<tipos>` no MDT
   e em cada OST (re-aplicado a cada run — é persistente e inofensivo)
4. **Check** — `lfs quota -q -p 0` no mount point do server

## Variáveis (defaults/main.yml)

| Variável | Default | O que é |
|---|---|---|
| `lustre_server_target` | `co1-srv` | alvo ssh do server |
| `lustre_ssh_opts` | ConnectTimeout=5, sem host key check | opções ssh |
| `lustre_fsname` | `lustre` | nome do filesystem |
| `lustre_mount_point` | `/mnt/lustre` | mount no server (check de quota) |
| `lustre_pools` | `lustre.disk` (12 OSTs), `lustre.lnbr` (4) | pool → OSTs |
| `lustre_mdt_targets` | `lustre-MDT0000` | MDTs da quota |
| `lustre_ost_targets` | `lustre-OST0000..000b` | OSTs da quota |
| `lustre_quota_types` | `usrgrp` | tipos de quota |
| `lustre_pools_quotas_verify` | `true` | roda o check no fim |

## Uso

No playbook (com tag para rodar só isto):

```yaml
- name: "Configurar pools e quotas no server"
  ansible.builtin.include_role:
    name: lustre_pools_quotas
    apply:
      tags:
        - pools_quotas
  tags:
    - pools_quotas
```

```bash
sudo ansible-playbook setup-lustre-cluster.yml --tags pools_quotas
```

**Cuidado:** não rode o playbook completo para "só criar o pool" — as
etapas anteriores fazem `llumount` + `llmount`, que re-formatam o
filesystem e apagam a árvore `/ibira`. A tag existe justamente para
isolar esta parte.
