---
adr_number: "004"
status: aceito
created: 2026-12-15
supersedes: ""
superseded_by: ""
---

# ADR 004: Versionamento SemVer da imagem por tag git, com incremento automático de minor

## Contexto

A imagem da aplicação é publicada no Docker Hub como `fabricioveronez/evento-encontros-tech`
(pública, pull anônimo pelo cluster). Faltava definir como cada imagem é identificada: o manifesto
do Kubernetes precisa apontar para uma versão específica, e é preciso saber qual versão roda e para
qual voltar. O repositório não tem tags git; o `pyproject.toml` declara `version = "0.1.0"`. Não há
processo de release.

## Alternativas Consideradas

- **SHA do commit como tag** (`:a1b2c3d`) — rastreável até o commit e sem processo de release, mas o
  número não comunica nada sobre a mudança.
- **Só `latest`** — o mais simples, mas o pod não sabe qual versão roda, o rollback é manual e o
  comportamento depende do `imagePullPolicy`.
- **SemVer com incremento guiado por Conventional Commits** (`fix:` → patch, `feat:` → minor,
  breaking → major) — preserva o significado do número, mas acopla a versão à disciplina das
  mensagens de commit.
- **SemVer com incremento automático fixo de minor** — previsível e simples; o número perde a
  distinção entre correção e funcionalidade.

## Decisão

A imagem segue **SemVer** (`X.Y.Z`), com a tag git `vX.Y.Z` como fonte da versão:

- Se o commit a publicar **já tem tag** `vX.Y.Z`, a pipeline usa essa versão.
- Se **não tem**, a pipeline calcula a próxima versão a partir da última tag, **incrementando o
  minor e zerando o patch** (`0.3.1` → `0.4.0`), cria a tag no git e publica a imagem com ela.
- **Nenhuma versão é republicada:** duas imagens diferentes nunca recebem o mesmo número.
- **Patch e major** só mudam por tag criada manualmente.

Pesou a simplicidade: a regra não depende do formato das mensagens de commit.

## Consequências

- **Positivas:** cada imagem tem versão única e rastreável a uma tag git; o manifesto aponta para uma
  versão explícita e o rollback é trocar a tag; criar versão não exige passo manual.
- **Negativas:** uma correção pura também sobe o minor — o número não distingue correção de
  funcionalidade; a pipeline precisa de permissão de escrita no repositório para criar tags.
- **Neutras / trade-offs aceitos:** *(premissa — confirme ou corrija)* a primeira versão é `0.1.0`,
  alinhada ao `pyproject.toml`; a imagem é publicada como `X.Y.Z` e `latest`, e o manifesto usa
  **sempre** `X.Y.Z` — nunca `latest`. O gatilho da release (disparo manual ou todo push na `main`)
  ficou **em aberto** e está registrado nas Pendências do TRD; com incremento fixo de minor, disparar
  a cada push infla a versão rapidamente.
