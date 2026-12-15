---
adr_number: "002"
status: aceito
created: 2026-12-14
supersedes: ""
superseded_by: ""
---

# ADR 002: Postgres acessível apenas pelo cluster DOKS, pela rede privada da VPC

## Contexto

O Postgres gerenciado da DigitalOcean tem dois endereços (público e privado) e, por padrão,
**aceita conexões de qualquer origem** até que trusted sources sejam configuradas. O endereço
privado só é alcançável por recursos da mesma VPC. Todas as conexões exigem TLS; a connection string
padrão usa `sslmode=require` (documentação DigitalOcean via Context7, consultada em 2026-12-14).

Cluster e banco ficam numa VPC dedicada, na região nyc1. A aplicação roda dentro do cluster; usuários
não podem acessar o banco.

## Alternativas Consideradas

- **Acesso público** (endereço público, sem trusted sources ou com IPs liberados) — simples para
  administrar de fora, mas expõe o banco à internet. Descartado.
- **CIDR da VPC como trusted source** — recomendação genérica da DigitalOcean. Com rede VPC-native
  (DOKS ≥ 1.31), os pods saem com IP da faixa de pods, que fica fora do CIDR da VPC: a aplicação pode
  ser bloqueada. Também libera qualquer recurso que um dia entre na VPC.
- **Trusted source do tipo `k8s` apontando para o cluster** — libera exatamente o consumidor do banco
  e acompanha o cluster mesmo que os nós mudem.

## Decisão

O banco aceita conexões **somente do cluster DOKS**, por uma trusted source do tipo `k8s`. A
aplicação conecta pelo **endereço privado**, com TLS (`?sslmode=require` na `DATABASE_URL`). Nenhum IP
ou CIDR externo é liberado.

## Consequências

- **Positivas:** banco fora do alcance da internet; o único consumidor é a aplicação. TLS resolvido
  só pela connection string, sem mudança de código (o psycopg2 aceita `sslmode` na URL).
- **Negativas:** administrar o banco de fora do cluster (ex.: `psql` local) exige liberar
  temporariamente o IP de quem acessa, ou passar por um pod no cluster. O endereço público continua
  existindo, protegido apenas pelas trusted sources.
- **Neutras / trade-offs aceitos:** pendência de verificação — confirmar no primeiro deploy se a
  regra `k8s` cobre os IPs dos pods na rede VPC-native. Se não cobrir, acrescentar a faixa de pods
  como trusted source; isso mantém a decisão, porque o acesso continua restrito ao cluster.
