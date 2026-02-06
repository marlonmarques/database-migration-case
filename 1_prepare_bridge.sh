#!/bin/bash

# ==============================================================================
# ETAPA 1: PREPARAÇÃO DA PONTE (VERSÃO BLINDADA)
# ==============================================================================

# Configurações do seu MySQL Local
LOCAL_USER="root"
LOCAL_PASS="1901ea37986a9ea9"
LOCAL_HOST="127.0.0.1"
LOCAL_PORT="3306"

# Configurações da Ponte (MySQL 5.7 Docker)
BRIDGE_PORT="3307"
BRIDGE_PASS="root"

DUMP_FILE="all_tenants_dump.sql"

echo "INICIANDO PREPARAÇÃO DA PONTE"
echo "================================"

# 1. Identificar tenants
echo "Listando tenants no MySQL Local..."
TENANTS=$(mysql -h $LOCAL_HOST -P $LOCAL_PORT -u $LOCAL_USER -p$LOCAL_PASS -N -e "SELECT schema_name FROM information_schema.schemata WHERE schema_name LIKE 'tenant_%'")

if [ -z "$TENANTS" ]; then
    echo "ERRO: Nenhum tenant encontrado no banco local."
    exit 1
fi
echo "Tenants encontrados."

# 2. Fazer Dump
echo "Exportando dados..."

mysqldump -h $LOCAL_HOST -P $LOCAL_PORT -u $LOCAL_USER -p$LOCAL_PASS \
    --databases $TENANTS \
    --skip-triggers \
    --add-drop-table \
    --default-character-set=utf8mb4 \
    --result-file="$DUMP_FILE"

if [ $? -ne 0 ]; then
    echo "Erro ao criar o dump."
    exit 1
fi


echo "🔧 Ajustando compatibilidade (MySQL 8 -> 5.7)..."
if [[ "$OSTYPE" == "darwin"* ]]; then
    # Mac OS
    sed -i '' 's/utf8mb4_0900_ai_ci/utf8mb4_unicode_ci/g' "$DUMP_FILE"
else
    # Linux
    sed -i 's/utf8mb4_0900_ai_ci/utf8mb4_unicode_ci/g' "$DUMP_FILE"
fi

echo "Dump criado e ajustado."


echo "Reiniciando container MySQL 5.7..."
docker rm -f mysql-bridge 2>/dev/null
docker run --name mysql-bridge \
    -e MYSQL_ROOT_PASSWORD=$BRIDGE_PASS \
    -p $BRIDGE_PORT:3306 \
    -d mysql:5.7 \
    --character-set-server=utf8mb4 \
    --collation-server=utf8mb4_unicode_ci

# 4. Loop de Espera
echo "Aguardando o MySQL 5.7 ficar pronto..."
MAX_RETRIES=30
COUNT=0
while ! mysql -h 127.0.0.1 -P $BRIDGE_PORT -u root -p$BRIDGE_PASS -e "SELECT 1;" >/dev/null 2>&1; do
    sleep 2
    COUNT=$((COUNT+1))
    echo -n "."
    if [ $COUNT -ge $MAX_RETRIES ]; then
        echo ""
        echo "Timeout: O MySQL Bridge não iniciou a tempo."
        exit 1
    fi
done
echo ""
echo "MySQL Bridge está ONLINE!"

# 5. Importar Dados
echo "Importando dados para a ponte..."

# MUDANÇA 4: Forçar FOREIGN_KEY_CHECKS=0 na sessão de importação
mysql -h 127.0.0.1 -P $BRIDGE_PORT -u root -p$BRIDGE_PASS \
      --default-character-set=utf8mb4 \
      --init-command="SET FOREIGN_KEY_CHECKS=0;" < "$DUMP_FILE"

if [ $? -eq 0 ]; then
    echo ""
    echo "SUCESSO TOTAL! Ponte pronta na porta $BRIDGE_PORT."
else
    echo "Falha na importação."
    exit 1
fi
