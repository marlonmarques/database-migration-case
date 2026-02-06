# Migração de Banco de Dados Multi-Tenant (MySQL → PostgreSQL)

Este repositório documenta uma migração real de produção envolvendo mais de 100 bases
de dados multi-tenant, migradas de MariaDB/MySQL para PostgreSQL utilizando schemas.

## Contexto
- ERP financeiro e fiscal em produção
- Arquitetura multi-tenant
- Necessidade de alta performance, integridade e escalabilidade
- Migração sem downtime

## Desafios Técnicos
- Compatibilidade MySQL 8 → MySQL 5.7
- Collations e charsets incompatíveis
- Preservação de chaves estrangeiras
- Isolamento entre tenants
- Migração automatizada e reexecutável

## Estratégia
- Container intermediário MySQL 5.7 como ponte
- Dump controlado por schema
- Normalização automática de charset/collation
- Migração via pgloader
- Criação dinâmica de schemas no PostgreSQL
- Validação pós-migração

## Resultado
- Consolidação de +100 bases em um único cluster PostgreSQL
- Redução de latência em até 60%
- Infraestrutura preparada para escala
- Processo totalmente automatizado

Este projeto representa uma experiência real de engenharia de dados aplicada
a sistemas SaaS em produção.
