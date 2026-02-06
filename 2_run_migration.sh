#!/bin/bash

# ==============================================================================
# ETAPA 2: MIGRAÇÃO FINAL (RELATÓRIO LIMPO)
# ==============================================================================

# Configurações da PONTE (MySQL 5.7 Docker)
MS_USER="root"
MS_PASS="root"
MS_HOST="127.0.0.1"
MS_PORT="3307"

# Configurações PostgreSQL (Destino)
PG_USER="user"
PG_PASS="123456"
PG_HOST="127.0.0.1"
PG_PORT="5432"
PG_DB="financeiro"
PG_CONTAINER="confere-finance-octane-pgsql-1"

# Imagem Oficial (Compatível com MySQL 5.7)
PG_LOADER_IMAGE="dimitri/pgloader:latest"

echo "INICIANDO MIGRAÇÃO (FINAL)"
echo "============================="

# 1. Verificar conexão com a Ponte
if ! mysql -h $MS_HOST -P $MS_PORT -u $MS_USER -p$MS_PASS -e "SELECT 1;" >/dev/null 2>&1; then
    echo "ERRO: MySQL Bridge (Porta $MS_PORT) não responde."
    echo "   Rode o script 1_prepare_bridge.sh primeiro."
    exit 1
fi

# 2. Listar Tenants
echo "Listando tenants na ponte..."
TENANTS=$(mysql -h $MS_HOST -P $MS_PORT -u $MS_USER -p$MS_PASS -N -e "
SELECT schema_name 
FROM information_schema.schemata 
WHERE schema_name LIKE 'tenant_%' 
ORDER BY schema_name;")

TOTAL=$(echo "$TENANTS" | wc -l)
COUNT=0

for DB_NAME in $TENANTS; do
    COUNT=$((COUNT+1))
    TARGET_SCHEMA="${DB_NAME#tenant_}"
    
    echo "========================================"
    echo "[$COUNT/$TOTAL] Migrando: $DB_NAME"
    echo "========================================"

    cat > load_config.load <<EOF
LOAD DATABASE
     FROM mysql://$MS_USER:$MS_PASS@$MS_HOST:$MS_PORT/$DB_NAME
     INTO postgresql://$PG_USER:$PG_PASS@$PG_HOST:$PG_PORT/$PG_DB

 WITH include drop, create tables, create indexes, reset sequences, foreign keys

 CAST 
      type tinyint to boolean drop typemod using tinyint-to-boolean,
      type datetime to timestamp drop default drop not null using zero-dates-to-null,
      type date drop not null using zero-dates-to-null,
      type bigint when unsigned to bigint drop typemod

 BEFORE LOAD DO
 \$\$ DROP SCHEMA IF EXISTS "$TARGET_SCHEMA" CASCADE; \$\$,
 \$\$ DROP SCHEMA IF EXISTS "$DB_NAME" CASCADE; \$\$

 AFTER LOAD DO
 \$\$ ALTER SCHEMA "$DB_NAME" RENAME TO "$TARGET_SCHEMA"; \$\$
;
EOF

    # Executa pgloader (Redirecionando logs excessivos para /dev/null se quiser limpar a tela)
    # Mas vamos manter verbose para garantir que veja erros
    docker run --rm --net=host \
        -v $(pwd)/load_config.load:/tmp/load_config.load \
        $PG_LOADER_IMAGE \
        pgloader --verbose /tmp/load_config.load > pgloader_output.log 2>&1

    # Verifica se deu erro no log
    if grep -q "FATAL" pgloader_output.log; then
        echo "ERRO NO PGLOADER. Veja pgloader_output.log"
        cat pgloader_output.log | grep "ERROR"
    else 
        # Validação
        TABLE_COUNT=$(docker exec $PG_CONTAINER psql -U $PG_USER -d $PG_DB -t -c "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = '$TARGET_SCHEMA';" | tr -d ' ')
        
        if [ "$TABLE_COUNT" -gt 0 ]; then
            echo "SUCESSO! Schema criado com $TABLE_COUNT tabelas."
        else
            echo "AVISO: Nenhuma tabela criada."
        fi
    fi

    rm load_config.load
    sleep 1
done

echo ""
echo "RELATÓRIO FINAL (Ignorando schemas de sistema):"
echo "------------------------------------------------"
# Este comando lista apenas os seus tenants, ignorando pg_temp e pg_toast
docker exec $PG_CONTAINER psql -U $PG_USER -d $PG_DB -c "
SELECT schema_name, 
       (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = schema_name) as tabelas
FROM information_schema.schemata 
WHERE schema_name NOT LIKE 'pg_%' 
  AND schema_name NOT IN ('information_schema', 'public')
ORDER BY schema_name;"

echo ""
echo "FIM! Pode limpar tudo com: docker rm -f mysql-bridge && rm all_tenants_dump.sql"
