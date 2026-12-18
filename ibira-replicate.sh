#!/bin/bash
set -euo pipefail

# =============================================================================
# LUSTRE /IBIRA — SCRIPT UNIFICADO DE REPLICAÇÃO ESTRUTURAL
# =============================================================================

LUSTRE_MOUNT="/mnt/lustre"
VIRTUAL_PATH="/ibira"
MOUNT="$VIRTUAL_PATH"

# -----------------------------------------------------------------------------
# CORES / OUTPUT
# -----------------------------------------------------------------------------
red='\033[0;31m'; green='\033[0;32m'; yellow='\033[1;33m'; cyan='\033[0;36m'
nc='\033[0m'
ok()  { echo -e "   ${green}✅${nc} $1"; }
nok() { echo -e "   ${red}❌${nc} $1"; }
warn(){ echo -e "   ${yellow}⚠️${nc} $1"; }
info(){ echo -e "   ${cyan}ℹ️${nc}  $1"; }

# -----------------------------------------------------------------------------
# VALIDAÇÕES INICIAIS
# -----------------------------------------------------------------------------
if [ "$EUID" -ne 0 ]; then
    echo -e "${red}❌ Execute como root (sudo $0)${nc}"; exit 1
fi

if ! command -v lfs &>/dev/null; then
    echo -e "${red}❌ Comando 'lfs' não encontrado. Instale o cliente Lustre.${nc}"; exit 1
fi

# -----------------------------------------------------------------------------
# 1. LINK SIMBÓLICO /ibira → /mnt/lustre
# -----------------------------------------------------------------------------
echo "--> Configurando link simbólico $VIRTUAL_PATH..."
if [ -d "$VIRTUAL_PATH" ] && [ ! -L "$VIRTUAL_PATH" ]; then
    warn "Diretório local '$VIRTUAL_PATH' detectado. Removendo..."
    rm -rf "$VIRTUAL_PATH"
fi
ln -sfn "$LUSTRE_MOUNT" "$VIRTUAL_PATH"
if [ ! -L "$VIRTUAL_PATH" ]; then
    nok "Falha ao criar link $VIRTUAL_PATH"; exit 1
fi
ok "Link: $VIRTUAL_PATH -> $LUSTRE_MOUNT"

# -----------------------------------------------------------------------------
# FUNÇÃO AUXILIAR: cria diretório e aplica project ID (sem recursividade)
# -----------------------------------------------------------------------------
lustre_mkdir() {
    local target="$1"
    local proj_id="${2:-0}"
    mkdir -p "$target"
    if [[ "$proj_id" -gt 0 ]]; then
        if lfs project -p "$proj_id" -s "$target" >/dev/null 2>&1; then
            return 0
        else
            return 1
        fi
    fi
    return 0
}

# -----------------------------------------------------------------------------
# 2. ESTRUTURAS DO AMBIENTE REMOTO (reais)
# -----------------------------------------------------------------------------

echo "--> Criando estruturas raiz com projetos..."
lustre_mkdir "$MOUNT/lnbio"   101 && ok "lnbio   -> 101" || nok "lnbio"
lustre_mkdir "$MOUNT/lnbr"    102 && ok "lnbr    -> 102" || nok "lnbr"
lustre_mkdir "$MOUNT/lnnano"  103 && ok "lnnano  -> 103" || nok "lnnano"

# Diretórios raiz sem projeto (0)
echo "--> Criando diretórios raiz sem projeto..."
for dir in dai \
           ".vander_nao_apagar_21_Ago_2024" \
           ".sirius" \
           ".tmp_vanderlei_DO_NOT_REMOVE_Please"; do
    mkdir -p "$MOUNT/$dir"
    ok "0 - $MOUNT/$dir"
done

# Subdiretórios de /ibira/lnbr (projeto 102 — fiel ao remoto)
echo "--> Populando /ibira/lnbr (projeto 102)..."
LNBR_DIRS=(
    biocomp stripe_test_12_Jan_2023 scratch "testfile-^Co"
    test_stripe_dir synapt_xs testfile metabolomics
    mount proteomics "testfile-fio" cryoEM
)
for d in "${LNBR_DIRS[@]}"; do
    lustre_mkdir "$MOUNT/lnbr/$d" 102 && ok "102 P /ibira/lnbr/$d" || nok "/ibira/lnbr/$d"
done

# Subdiretórios de /ibira/lnbio (projeto 101)
echo "--> Populando /ibira/lnbio (projeto 101)..."
lustre_mkdir "$MOUNT/lnbio/archive"  101 && ok "101 P /ibira/lnbio/archive"
lustre_mkdir "$MOUNT/lnbio/backups"   101 && ok "101 P /ibira/lnbio/backups"

# Subdiretórios de /ibira/lnnano (projeto 103)
echo "--> Populando /ibira/lnnano (projeto 103)..."
mkdir -p "$MOUNT/lnnano"
# Nota: no remoto isso é um arquivo; aqui criamos como arquivo para fidelidade
touch "$MOUNT/lnnano/ajustar-permissoes.sh" 2>/dev/null || true
lfs project -p 103 -s "$MOUNT/lnnano/ajustar-permissoes.sh" >/dev/null 2>&1 && \
    ok "103 P /ibira/lnnano/ajustar-permissoes.sh (arquivo)" || \
    nok "/ibira/lnnano/ajustar-permissoes.sh"

# Subdiretórios de /ibira/lnls (sem projeto próprio)
echo "--> Populando /ibira/lnls (projeto 0)..."
mkdir -p "$MOUNT/lnls/scratch"
mkdir -p "$MOUNT/lnls/uvx"
mkdir -p "$MOUNT/lnls/labs/swc"
mkdir -p "$MOUNT/lnls/tape-restore"
ok "0 - /ibira/lnls/{scratch,uvx,labs,tape-restore}"

# Subdiretórios de /ibira/lnls/labs/swc
echo "--> Populando /ibira/lnls/labs/swc..."
lustre_mkdir "$MOUNT/lnls/labs/swc/archiver-data"                    105 && ok "105 P archiver-data"
mkdir -p "$MOUNT/lnls/labs/swc/EPICS-windows-set-for-ThorLabs"      && ok "0   EPICS-windows-set-for-ThorLabs"
mkdir -p "$MOUNT/lnls/labs/swc/reference-files"                       && ok "0   reference-files"
mkdir -p "$MOUNT/lnls/labs/swc/clonezilla"                            && ok "0   clonezilla"
mkdir -p "$MOUNT/lnls/labs/swc/MachineStudies"                        && ok "0   MachineStudies"
mkdir -p "$MOUNT/lnls/labs/swc/tmp"                                   && ok "0   tmp"
mkdir -p "$MOUNT/lnls/labs/swc/pimega"                                && ok "0   pimega"

# Beamlines (IDs 1–17)
echo "--> Configurando Beamlines (IDs 1–17)..."
BEAMLINES=(
    "1:carcara"      "2:carnauba"     "3:caterete"     "4:cedro"
    "5:ema"          "6:imbuia"      "7:ipe"          "8:jatoba"
    "9:manaca"      "10:mogno"       "11:paineira"    "12:quati"
    "13:sabia"      "14:sape"        "15:sapucaia"    "16:sibipiruna"
    "17:tatu"
)
for entry in "${BEAMLINES[@]}"; do
    IFS=: read -r id name <<< "$entry"
    lustre_mkdir "$MOUNT/lnls/beamlines/$name" "$id" && \
        ok "ID $id $name" || nok "ID $id $name"
done

# Ariranha (beamline sem projeto atribuído no remoto)
mkdir -p "$MOUNT/lnls/beamlines/ariranha" && ok "0   ariranha"

# -----------------------------------------------------------------------------
# 3. ESTRUTURAS ADICIONAIS (ex-script secundário, IDs 18–39)
# -----------------------------------------------------------------------------
echo "--> Criando estruturas adicionais..."

# lnls/accelerator (18–20)
lustre_mkdir "$MOUNT/lnls/accelerator/physics"      18 && ok "18  accelerator/physics"
lustre_mkdir "$MOUNT/lnls/accelerator/diagnostics"  19 && ok "19  accelerator/diagnostics"
lustre_mkdir "$MOUNT/lnls/accelerator/magnets"      20 && ok "20  accelerator/magnets"

# lnls/controls (21–23)
lustre_mkdir "$MOUNT/lnls/controls/epics"   21 && ok "21  controls/epics"
lustre_mkdir "$MOUNT/lnls/controls/plc"     22 && ok "22  controls/plc"
lustre_mkdir "$MOUNT/lnls/controls/timing"  23 && ok "23  controls/timing"

# lnls/computing (24–26)
lustre_mkdir "$MOUNT/lnls/computing/hpc"      24 && ok "24  computing/hpc"
lustre_mkdir "$MOUNT/lnls/computing/storage"  25 && ok "25  computing/storage"
lustre_mkdir "$MOUNT/lnls/computing/network"  26 && ok "26  computing/network"

# lnbio adicional (27–29) — complementa archive/backups já criados
lustre_mkdir "$MOUNT/lnbio/genomics"      27 && ok "27  lnbio/genomics"
lustre_mkdir "$MOUNT/lnbio/proteomics"    28 && ok "28  lnbio/proteomics"
lustre_mkdir "$MOUNT/lnbio/microscopy"    29 && ok "29  lnbio/microscopy"

# lnnano adicional (30–32) — complementa ajustar-permissoes.sh
lustre_mkdir "$MOUNT/lnnano/fabrication"         30 && ok "30  lnnano/fabrication"
lustre_mkdir "$MOUNT/lnnano/characterization"    31 && ok "31  lnnano/characterization"
lustre_mkdir "$MOUNT/lnnano/simulation"          32 && ok "32  lnnano/simulation"

# lnbr adicional (33–35) — complementa biocomp, cryoEM, etc.
lustre_mkdir "$MOUNT/lnbr/biofuels"      33 && ok "33  lnbr/biofuels"
lustre_mkdir "$MOUNT/lnbr/enzymes"       34 && ok "34  lnbr/enzymes"
lustre_mkdir "$MOUNT/lnbr/fermentation"  35 && ok "35  lnbr/fermentation"

# shared (36–37)
lustre_mkdir "$MOUNT/shared/common"  36 && ok "36  shared/common"
lustre_mkdir "$MOUNT/shared/collab"  37 && ok "37  shared/collab"

# scratch (38–39)
lustre_mkdir "$MOUNT/scratch/tmp"   38 && ok "38  scratch/tmp"
lustre_mkdir "$MOUNT/scratch/test"  39 && ok "39  scratch/test"

# -----------------------------------------------------------------------------
# RESUMO FINAL
# -----------------------------------------------------------------------------
echo ""
echo "=================================================="
echo -e "  ${green}✔ ESTRUTURA /ibira CONCLUÍDA${nc}"
echo "=================================================="
echo ""
echo "Link simbólico:"
ls -ld "$VIRTUAL_PATH"
echo ""
echo "Verificação rápida de projetos (beamlines):"
lfs project "$MOUNT/lnls/beamlines" 2>/dev/null || true
echo ""
echo "Diretórios criados sob /ibira:"
find "$MOUNT" -maxdepth 3 -type d | sort | head -n 40
echo ""
echo "Total de diretórios:"
find "$MOUNT" -type d | wc -l
