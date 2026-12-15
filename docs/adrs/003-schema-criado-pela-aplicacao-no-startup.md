---
adr_number: "003"
status: aceito
created: 2026-12-14
supersedes: ""
superseded_by: ""
---

# ADR 003: Schema criado pela aplicação ao subir (`create_all`), sem migration versionada

## Contexto

A aplicação chama `Base.metadata.create_all()` ao importar o módulo (`src/main.py`). Com 2 réplicas
e vários workers do gunicorn em cada uma, isso roda em todo processo que sobe. O schema atual é uma
única tabela, estável. O projeto é didático.

## Alternativas Consideradas

- **Migration versionada (ex.: Alembic) em um Job antes do rollout** — versiona o schema, aplica
  alterações em tabelas existentes, roda uma única vez e desacopla a subida da aplicação do banco.
  Exige mudar a aplicação e acrescentar uma ferramenta e um passo ao deploy.
- **Manter o `create_all()` ao subir** — nada muda no código nem no deploy; suficiente enquanto o
  schema não evoluir.

## Decisão

O schema continua sendo criado pela própria aplicação, via `create_all()`, em cada processo que sobe.
Não haverá Job de migration. Pesou a simplicidade: schema atual estável e projeto didático.

## Consequências

- **Positivas:** nenhuma ferramenta nova nem passo extra no deploy; banco vazio é inicializado
  sozinho na primeira subida.
- **Negativas:** `create_all()` **só cria tabelas ausentes** — não versiona e **não altera tabelas
  existentes**; uma coluna nova no modelo não chega a um banco já criado e a aplicação quebra em
  tempo de execução. Na primeira subida com banco vazio, processos concorrentes podem disputar a
  criação da mesma tabela: um deles pode falhar com objeto duplicado e reiniciar até estabilizar. A
  subida do pod depende do banco estar disponível.
- **Neutras / trade-offs aceitos:** gatilho de revisão — a primeira mudança em tabela existente
  obriga a adotar migration versionada, via ADR novo que substitua este.
