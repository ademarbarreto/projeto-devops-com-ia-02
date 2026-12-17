---
spec_format_version: 2
projeto: encontros-tech
date_created: 2026-12-16
last_updated: 2026-12-17
---

# Especificação da pipeline — encontros-tech

> Contrato da pipeline de CI/CD do projeto, neutro de plataforma. Criado e mantido pela skill
> `especificar-pipeline`; implementado a partir dele (ex.: `pipeline-github-actions`).
> Descreve **política** (o quê e sob qual regra), nunca **mecanismo** (sintaxe, actions, runners).
> Termos com significado fixo: ver o glossário da skill.
> Item que não se aplica recebe "Não definido — <motivo>"; nenhuma seção é omitida.
> Origem de cada item: [usuário] decidido pelo usuário; [projeto] fato inferido dos arquivos;
> [busca: fonte, AAAA-MM-DD] fato verificado numa fonte externa. Item em aberto fica em Pendências.

---

## 1. Visão geral

Valida toda proposta de mudança sem publicar nada e, a cada merge na branch principal, gera uma
versão SemVer da imagem `fabricioveronez/evento-encontros-tech`, publica no Docker Hub e implanta
no cluster DOKS (ambiente único, didático), sem passo manual. [usuário]

| Pipeline | Eventos de disparo | O que entrega |
|---|---|---|
| CI | Proposta de mudança para a branch principal; mudança na branch principal (merge) [usuário] | Na proposta de mudança: código, Dockerfile e manifests aprovados nos gates; imagem construída e descartada (nada é publicado). Na branch principal: além disso, imagem `X.Y.Z` e `latest` no Docker Hub e tag git `vX.Y.Z` [usuário] |
| CD | Conclusão **com sucesso** da CI na branch principal [usuário] | A versão `X.Y.Z` publicada pela CI rodando no cluster e verificada [usuário] |

A publicação da imagem pertence à CI: a CI entrega o artefato versionado e a CD só implanta o que a
CI publicou, sem construir nada. [usuário]

Mudança que toca **só** documentação (`docs/`, arquivos `*.md`) não dispara a CI e, portanto, nem a
CD. [usuário]

---

## 2. Estágios e dependências

| Pipeline | Estágio | Entrega | Depende de | Roda em |
|---|---|---|---|---|
| CI | validar | GATE-001 a GATE-004 aprovados [usuário] | — | proposta de mudança; branch principal |
| CI | empacotar | Imagem construída a partir do `Dockerfile`; em proposta de mudança, descartada sem publicar [usuário] | validar | proposta de mudança; branch principal |
| CI | publicar | Versão calculada; imagem publicada como `X.Y.Z` e `latest`; **depois** disso, a tag git `vX.Y.Z` criada no commit [projeto] [usuário] | empacotar | só branch principal |
| CD | implantar | Versão `X.Y.Z` lida da tag `vX.Y.Z` do commit que a CI publicou; manifests de `k8s/` **desse commit** aplicados no cluster com essa imagem; rollout concluído e saudável [usuário] | publicar (CI concluída com sucesso) | só branch principal |
| CD | verificar | REQ-001 a REQ-004 confirmados fora da plataforma de CI [usuário] | implantar | só branch principal |

A CD nunca roda se a CI da branch principal falhar ou for cancelada. Commit sem tag `vX.Y.Z` (a CI
não publicou) faz a CD parar sem implantar. [usuário]

**Regra de versão** (ADR 004) [projeto]:
- Se o commit já tem a tag `vX.Y.Z`, usa essa versão.
- Se não tem, a próxima versão é a última tag com o **minor incrementado e o patch zerado** (`0.3.1` → `0.4.0`).
- Nenhuma versão é republicada: duas imagens diferentes nunca recebem o mesmo número.
- Patch e major só mudam por tag criada manualmente.
- O manifesto implantado usa sempre `X.Y.Z`, nunca `latest`.

**Ordem dentro de publicar** [usuário]: a tag git só é criada **depois** de a imagem estar
publicada. Uma execução cancelada no meio pode, no máximo, pular um número de versão. Ela nunca
deixa uma tag sem imagem.

**Versão no manifesto** [usuário]: o deploy aplica os manifests com a versão recém-publicada **sem
commitar** a alteração de volta no repositório. A versão gravada em `k8s/20-deployment.yaml` é só
referência.

Em proposta de mudança, a pipeline **nunca** publica imagem, nunca cria tag, nunca implanta e
nunca lê dado sensível. [usuário]

```mermaid
flowchart LR
  subgraph PR["CI (proposta de mudança)"]
    v1[validar] --> e1["empacotar<br/>(descarta)"]
  end
  subgraph CIM["CI (branch principal)"]
    v2[validar] --> e2[empacotar] --> p["publicar<br/>imagem → tag git"]
  end
  subgraph CD["CD (CI da branch principal com sucesso)"]
    i[implantar] --> c[verificar]
  end
  p -- "versão X.Y.Z" --> i
```

---

## 3. Gates

| ID | Antes de | Critério | Se falhar | Bypass |
|---|---|---|---|---|
| GATE-001 | empacotar | Toda a suíte de testes (`pytest`, `src/tests`) passa [projeto] [usuário] | A execução para; nada é construído nem publicado | Nenhum [usuário] |
| GATE-002 | empacotar | Lint do código Python com **Ruff**, versão fixa, sem nenhum achado num **conjunto de regras explícito**: Pyflakes, pycodestyle, pyupgrade, flake8-bugbear, flake8-simplify e isort. O conjunto fica declarado na configuração, nunca herdado do padrão da versão, que muda entre releases [usuário] [busca: PyPI e documentação do Ruff, 2026-12-16] | A execução para; nada é construído nem publicado | Nenhum [usuário] |
| GATE-003 | empacotar | Lint do `Dockerfile` com **hadolint**, versão fixa e a configuração da skill `docker-practices`, sem achado reprovador [usuário] | A execução para; nada é construído nem publicado | Nenhum [usuário] |
| GATE-004 | empacotar | Esquema dos manifests de `k8s/` válido no **kubeconform em modo estrito** (campo desconhecido reprova; esquema ausente não é ignorado), contra a versão do cluster de destino, Kubernetes 1.37 [projeto] [usuário] | A execução para; nada é construído nem publicado | Nenhum [usuário] |

Os quatro gates rodam nos dois eventos (proposta de mudança e branch principal) e não precisam de
dado sensível nem de acesso ao cluster. [usuário]

Não há validação dos manifests contra a API do cluster (dry-run no servidor), por decisão do
usuário. Erros semânticos que o esquema não vê (selector × labels, requests × limits, campo
imutável) só aparecem no estágio implantar. [usuário]

---

## 4. Ambientes e promoção

| Ordem | Ambiente | Destino | Como recebe a versão | Aprovação humana |
|---|---|---|---|---|
| 1 | Único (didático, serve usuários) [projeto] | Cluster DOKS 1.37 em `nyc1`, namespace `encontros-tech` [projeto] | Automático, depois dos gates, a cada merge na branch principal [usuário] | Não [usuário] |

Não há promoção entre ambientes: o ambiente é único (TRD). [projeto]

**Rollback:** Não definido. O usuário optou por não ter política de rollback na pipeline. Voltar a
uma versão anterior é uma intervenção manual, fora da pipeline. Todas as versões publicadas
continuam disponíveis no registry (seção 7). [usuário]

---

## 5. Identidade e acessos

| ID | Quem/qual estágio | Acessa | Nível mínimo | Tipo de credencial |
|---|---|---|---|---|
| SEC-001 | Todos os estágios | Repositório do projeto | Leitura [usuário] | Identidade própria da pipeline |
| SEC-002 | publicar (só branch principal) | Repositório do projeto | Escrita restrita à criação da tag de versão; o ADR 004 exige criar a tag [projeto] | Identidade própria da pipeline |
| SEC-003 | publicar (só branch principal) | Docker Hub, conta `fabricioveronez` | Publicar a imagem. **Risco aceito:** a credencial é o usuário e a **senha da conta**, que dão acesso total à conta (configurações, apagar repositórios), não só a publicação [usuário] | Estática (DATA-001). Federação só existe para contas de organização em plano Team/Business, e o token pessoal não pode ser limitado a um repositório [busca: documentação Docker, 2026-12-16] |
| SEC-004 | implantar e verificar (só branch principal) | Cluster DOKS | Implantar no namespace `encontros-tech`. **Risco aceito:** a credencial é **cluster-admin**, porque as credenciais emitidas pela DigitalOcean para os papéis Owner/Member entram com esse nível [usuário] [busca: documentação DigitalOcean, 2026-12-16] | Estática: kubeconfig (DATA-002). A DOKS não oferece identidade federada para uma pipeline externa; o SSO via OIDC é para pessoas e está em preview [busca: documentação DigitalOcean, 2026-12-16] |

As imagens públicas são baixadas pelo cluster de forma anônima, e a pipeline não fornece credencial
para isso. [projeto]

---

## 6. Dados sensíveis

| ID | Dado | Serve a | Guardado em | Quem pode ler | Quem fornece o valor | Validade e renovação |
|---|---|---|---|---|---|---|
| DATA-001 | Usuário e senha da conta Docker Hub [usuário] | SEC-003 | Cofre de segredos da plataforma de CI | Só o estágio publicar, em execução da branch principal; **nunca** proposta de mudança nem fork [usuário] | O usuário; o valor nunca passa pelo agente [usuário] | Sem validade. Trocada pelo usuário se houver suspeita de vazamento. Deixa de funcionar se a conta ativar 2FA [usuário] |
| DATA-002 | Kubeconfig do cluster DOKS, credencial cluster-admin [usuário] | SEC-004 | Cofre de segredos da plataforma de CI | Só os estágios implantar e verificar, em execução da branch principal; **nunca** proposta de mudança nem fork [usuário] | O usuário, gerado na DigitalOcean; o valor nunca passa pelo agente [usuário] | **90 dias**, definidos na geração; o padrão da DigitalOcean seria 7 dias [busca: documentação DigitalOcean, 2026-12-16]. Renovação manual pelo usuário antes de vencer [usuário] |

Os segredos da aplicação (`DATABASE_URL`, `SECRET_KEY`) ficam num Secret criado no provisionamento,
fora da pipeline, que não os lê nem os escreve. [projeto]

Nenhum dado desta seção aparece em log, artefato ou imagem.

---

## 7. Restrições operacionais

| Dimensão | Restrição |
|---|---|
| Tempo máximo | Validação (validar + empacotar) em até 10 min; publicar + implantar em até 15 min, com até 5 min de espera pelo rollout saudável [usuário] |
| Orçamento de execução | Limitado: mudança que toca só documentação (`docs/`, `*.md`) não dispara nenhuma pipeline [usuário] |
| Concorrência | A execução mais nova cancela a anterior, **em todos os eventos e nas duas pipelines**, inclusive na branch principal e durante o deploy [usuário]. Uma CI cancelada não dispara a CD. A ordem "imagem antes da tag" (seção 2) impede tag sem imagem. Um rollout cancelado continua no cluster, e só a verificação daquela execução se perde |
| Onde executa | Sem restrição: o Docker Hub e a API do cluster são públicos [usuário] |
| Retenção de artefatos | Imagens publicadas ficam para sempre, sem limpeza automática. O resto segue o padrão da plataforma [usuário] |

---

## 8. Critério de entrega

| ID | Pipeline | Critério verificável | Como verificar |
|---|---|---|---|
| REQ-001 | CD | A imagem `fabricioveronez/evento-encontros-tech:X.Y.Z` existe no Docker Hub e permite pull anônimo [usuário] | Consultar o registry pela tag e baixar a imagem sem autenticação |
| REQ-002 | CD | A tag `vX.Y.Z` existe no repositório remoto e aponta para o commit que gerou a imagem [usuário] | Listar as tags do remoto e comparar o commit |
| REQ-003 | CD | O Deployment `encontros-tech` no namespace `encontros-tech` usa a imagem `X.Y.Z` e tem 2/2 réplicas prontas [usuário] | Consultar o Deployment no cluster |
| REQ-004 | CD | O IP público do Load Balancer responde 200 em `/`, e `/metrics` expõe `app_info` com `version="X.Y.Z"` [usuário] [projeto] | Requisições HTTP ao IP público do Service |

---

## Pendências

- **Código atual reprova no GATE-002.** O Ruff 0.17.7 com o conjunto de regras escolhido encontra
  47 achados em `src/` (23 corrigíveis automaticamente; a maior parte do resto são linhas longas).
  Destrava com um commit de correção antes da primeira execução, ou com exceções justificadas na
  configuração do linter.
- **Tags de versão desalinhadas com o registry.** O Docker Hub já tem `0.1.0` e `0.2.0`, mas o
  remoto do git não tem nenhuma tag (a `v0.1.0` só existe localmente). Sem alinhar, a primeira
  execução recalcularia uma versão já publicada. Destrava com uma ação manual do usuário, uma vez
  só: enviar `v0.1.0` ao remoto e criar `v0.2.0` no commit que gerou a imagem `0.2.0`, para a
  pipeline começar em `0.3.0`.
