# TRD — Technical Requirements Document

> Documento técnico global do projeto. Criado e atualizado via skill `escrever-trd`.
> Carregado automaticamente por `preparar-execucao` e `implementar-task` como contexto global.
> Granularidade baixa: cobre o que é global e estável. Regras finas ficam em ADRs.
>
> **Origem:** brainstorm de arquitetura de deploy de 2026-12-14 (Kubernetes na DigitalOcean).
> **Contexto:** projeto **didático**, sem objetivo de produção — economia é restrição declarada.
> **Escopo desta versão:** definição de arquitetura de deploy. Fora de escopo: provisionamento dos
> recursos (feito via CLI `doctl`, fora desta especificação), IaC, CI/CD e coleta de métricas.
> A **política** de nome e versão da imagem está em escopo (ADR 004); a pipeline que a aplica, não.

---

## Stack

| Dimensão | Valor |
|---|---|
| Linguagem principal | Python `>=3.12,<3.14` (`.python-version`: 3.12) |
| Runtime / plataforma | Contêiner Linux em Kubernetes — **DOKS 1.37** (`1.37.2-do.3`), região **nyc1** |
| Framework principal | Flask 3.0 servido por gunicorn 21.2; SQLAlchemy 2.0 + psycopg2 |
| Banco de dados | **PostgreSQL 18** gerenciado pela DigitalOcean (Managed Databases), nó único |
| Ferramentas de build | Imagem de contêiner (Dockerfile ainda inexistente no repositório) |
| Gerenciador de pacotes | `uv` (`pyproject.toml` + `uv.lock`) |
| Registry de imagem | **Docker Hub**, imagem **pública**, sem `imagePullSecret` |
| Imagem | `fabricioveronez/evento-encontros-tech` |
| Versionamento da imagem | SemVer `X.Y.Z` a partir da tag git `vX.Y.Z`; sem tag no commit, a pipeline incrementa o **minor**, cria a tag e publica — [ADR 004](adrs/004-versionamento-semver-da-imagem.md). Tags publicadas: `X.Y.Z` e `latest` |

Versões de plataforma: DOKS disponível em 1.34–1.37 e Postgres em 15–18 na DigitalOcean
*(Verificado — `doctl kubernetes options versions` / `doctl databases options versions`,
2026-12-14)*. As escolhas pelas mais recentes são premissa (projeto novo, sem restrição).

---

## Arquitetura

### Padrão arquitetural

Monólito web em camadas (routers → services → models), stateless, executado como múltiplas
réplicas atrás de um Load Balancer, com estado persistido somente no Postgres gerenciado.

### Topologia de deploy

```mermaid
flowchart TB
    user(["Usuários (Internet)"])
    hub[("Docker Hub<br/>imagem pública")]
    lb["DO Load Balancer<br/>IP público · HTTP :80<br/>(Service type: LoadBalancer)"]

    subgraph vpc["VPC dedicada · nyc1"]
        subgraph doks["DOKS 1.37 · control plane sem HA"]
            svc["Service<br/>type: LoadBalancer"]
            subgraph w1["Worker node 1"]
                pod1["Pod encontros-tech<br/>gunicorn + Flask"]
            end
            subgraph w2["Worker node 2"]
                pod2["Pod encontros-tech<br/>gunicorn + Flask"]
            end
        end
        db[("Postgres 18 gerenciado<br/>nó único<br/>trusted source: cluster (k8s)")]
    end

    user -- "HTTP, sem TLS<br/>(ADR 001)" --> lb
    lb --> svc
    svc --> pod1
    svc --> pod2
    pod1 -- "endereço privado · TLS<br/>sslmode=require (ADR 002)" --> db
    pod2 -- "endereço privado · TLS<br/>sslmode=require (ADR 002)" --> db
    hub -. "pull anônimo" .-> w1
    hub -. "pull anônimo" .-> w2
```

> Provisionado em 2026-12-16 via `doctl`, recursos `devops-com-ia` (VPC `10.116.16.0/20`, pods `10.150.0.0/16`,
> Services `10.116.64.0/19`). A trusted source `k8s` **cobre os IPs dos pods VPC-native** *(Verificado — readiness
> em `/` e escrita no banco a partir dos pods, 2026-12-16)*.
> Faixas de pods e Services: atribuídas pela DigitalOcean no provisionamento. O endereço público do
> Postgres existe, mas fica bloqueado pelas trusted sources (só o cluster é liberado).

### Componentes de infraestrutura

| Componente | Definição | Estado |
|---|---|---|
| Região | `nyc1` para todos os recursos (a VPC é regional; cluster e banco obrigatoriamente juntos). DOKS e Postgres disponíveis em nyc1 *(Verificado — `doctl`, 2026-12-14)* | Decidido |
| VPC | **Dedicada e exclusiva** ao cluster e ao banco | Decidido |
| Faixas de pods e Services | **Atribuídas pela DigitalOcean no provisionamento**; a spec não fixa faixa nem tamanho. `--cluster-subnet`/`--service-subnet` são opcionais no `doctl`; o cluster entra na VPC via `--vpc-uuid` *(Verificado — `doctl kubernetes cluster create --help`, 2026-12-14)*. As faixas **não podem ser ampliadas depois** *(Verificado — docs DigitalOcean via Context7, 2026-12-14)* | Decidido |
| Cluster | DOKS, **2 worker nodes** `s-2vcpu-2gb`, control plane **sem HA** (economia) | Decidido |
| Aplicação | Deployment com **2 réplicas** distribuídas entre os nós; atualização por **rolling update** padrão | Inferido |
| Imagem no manifesto | `fabricioveronez/evento-encontros-tech:X.Y.Z` — sempre a versão exata, **nunca `latest`** (ADR 004) | Inferido |
| Exposição | Service `type: LoadBalancer`, HTTP pelo IP, sem Ingress/domínio/TLS — [ADR 001](adrs/001-exposicao-via-service-loadbalancer-http.md) | Decidido |
| Banco | Postgres gerenciado, **nó único** `db-s-1vcpu-1gb` (sem standby, por economia); acesso **somente pelo cluster** via endereço privado — [ADR 002](adrs/002-postgres-acessivel-apenas-pelo-cluster.md) | Decidido |
| Schema | `create_all()` no startup de cada processo, sem Job de migration — [ADR 003](adrs/003-schema-criado-pela-aplicacao-no-startup.md) | Decidido |
| Configuração | Variáveis de ambiente; `DATABASE_URL` (endereço privado + `?sslmode=require`) e `SECRET_KEY` entregues por **Secret** do Kubernetes, criado no provisionamento | Inferido |
| Sistema de arquivos | `emptyDir` montado em `/tmp` para `PROMETHEUS_MULTIPROC_DIR` (a app escreve ali no startup, mesmo sem coleta de métricas) | Inferido |
| Ambientes | Um único ambiente, didático | Inferido |

### Fluxos

1. **Requisição:** usuário → IP do Load Balancer → Service → pod → Postgres (rede privada, TLS).
2. **Subida do pod:** pull anônimo da imagem no Docker Hub → gunicorn sobe os workers → cada worker
   executa `create_all()` → app responde. Se o banco estiver indisponível, o pod não sobe.

### Estrutura de pastas dominante

```
src/
├── main.py      # criação da app Flask, create_all, métricas, registro de blueprints
├── core/        # settings (env vars), engine/sessão do banco, logging
├── routers/     # blueprints: API JSON (/api/events) e páginas HTML
├── services/    # regras de negócio sobre eventos
├── models/      # modelos SQLAlchemy
├── schemas/     # validação com Pydantic
├── templates/   # Jinja2
├── static/      # CSS/JS
└── tests/       # pytest
```

### Módulos / camadas principais

| Módulo | Responsabilidade |
|---|---|
| `core/settings.py` | Lê configuração do ambiente; `DATABASE_URL` cai para `localhost` se ausente |
| `core/database.py` | `create_engine(DATABASE_URL)` com pool padrão do SQLAlchemy; fábrica de sessões |
| `routers/` | Rotas HTTP (API e páginas) |
| `services/event_service.py` | CRUD de eventos; edição por token |

### Riscos aceitos

- Tráfego HTTP sem criptografia entre usuário e Load Balancer (ADR 001).
- Postgres em nó único e control plane sem HA: o banco é ponto único de falha.
- Pull anônimo do Docker Hub sujeito a rate limit por IP (ver Dependências Externas).
- `create_all` não versiona nem altera tabelas existentes; disputa possível na primeira subida (ADR 003).

### Pendências

| Pendência | Motivo | O que destrava |
|---|---|---|
| Endpoint de health para probes | Não existe; a rota `/` consulta o banco (liveness nela reiniciaria pods quando o banco cair) | Decidir entre criar `/health` na app ou usar probe TCP |
| Conexões vs. limite do plano do banco | 2 réplicas × workers do gunicorn × até 15 conexões por processo (pool padrão do SQLAlchemy — a confirmar) | Definir plano do banco e número de workers |
| `SECRET_KEY` fixa no código (`src/main.py`) | Credencial hardcoded | Ler de variável de ambiente (entregue por Secret) |
| Repositório no Docker Hub inexistente | `fabricioveronez/evento-encontros-tech` não existe *(Verificado — 404 em `hub.docker.com/v2/repositories`, 2026-12-15)*; o primeiro push o cria com a visibilidade padrão da conta, e se for privada o pull anônimo falha (`ImagePullBackOff`) | Criar o repositório como **público** antes do primeiro push |
| Gatilho da release | Não decidido (ADR 004); com incremento fixo de minor, release a cada push na `main` infla a versão | Escolher entre disparo manual e todo push na `main` |
| Backup e retenção do banco | Não discutido; adota-se o padrão da DigitalOcean, retenção não verificada | Verificar a política padrão de backup do Managed Postgres |

---

## Requisitos Não-Funcionais

| Dimensão | Requisito |
|---|---|
| Performance | Não definido (projeto didático, tráfego baixo; tudo síncrono) |
| Disponibilidade / SLA | Sem SLA. Aplicação tolera a perda de 1 nó (2 nós × 2 réplicas). Banco em nó único e control plane sem HA — indisponibilidade do banco derruba a aplicação |
| Escalabilidade | Réplicas fixas (2); sem HPA nem cluster autoscaler |
| Segurança | Banco sem acesso público, aceita só o cluster (ADR 002); TLS obrigatório até o banco (`sslmode=require`); credenciais via Secret. Acesso do usuário **em HTTP sem TLS** (ADR 001). Sem autenticação de usuários: edição controlada por token de edição |
| Observabilidade | Coleta de métricas **fora de escopo**; a app expõe `/metrics` (Prometheus) mas nada coleta. Logs no stdout do contêiner |

---

## Dependências Externas

| Serviço / Sistema | Tipo | Constraint relevante | Dono |
|---|---|---|---|
| DigitalOcean Kubernetes (DOKS) | Plataforma gerenciada | Rede VPC-native (≥1.31); faixas de pods/Services não ampliáveis após a criação *(Context7, 2026-12-14)* | externo — DigitalOcean |
| DigitalOcean Managed PostgreSQL | Banco gerenciado | TLS obrigatório em todas as conexões; aceita qualquer origem até haver trusted sources; endereço privado só alcançável na mesma VPC *(Context7, 2026-12-14)* | externo — DigitalOcean |
| DigitalOcean Load Balancer | Provisionado pelo Service `LoadBalancer` | Cobrado à parte por Service; IP muda se o Service for recriado | externo — DigitalOcean |
| Docker Hub | Registry de imagens | Pull anônimo: 100 pulls / 6 h por IPv4 (200 autenticado gratuito) *([docs Docker](https://docs.docker.com/docker-hub/usage/pulls/), 2026-12-14)* | externo — Docker |

---

## Padrões

### Testes

| Item | Valor |
|---|---|
| Framework | pytest 8.3 |
| Comando completo | `uv run pytest` (config em `pyproject.toml`: `testpaths = src/tests`) |
| Cobertura mínima | não definida |
| Estratégia | unitários de services; sem testes de integração ou E2E automatizados |

### Estilo de código

- **Linter:** Ruff 0.17.7 (fixo no grupo dev e em `required-version`), com conjunto de regras explícito em `pyproject.toml`: Pyflakes (F), pycodestyle (E/W), pyupgrade (UP), flake8-bugbear (B), flake8-simplify (SIM) e isort (I). É o GATE-002 da pipeline (`docs/pipeline.md`)
- **Formatter:** não configurado
- **Convenções de nomenclatura:** snake_case para funções e módulos, PascalCase para classes (PEP 8)

### Error handling

Exceções de domínio explícitas nos services (ex.: `EventNotFoundError`), traduzidas para respostas
HTTP nos routers.

### Logging

- **Formato:** texto (`LOG_FORMAT`: `colored` | `simple`) no stdout
- **Nível padrão:** `INFO` (`DEBUG` quando `DEBUG=true`)
- **Biblioteca:** `logging` da stdlib (`core/logging.py`)

### Autenticação / autorização

Não há autenticação de usuários. A edição de um evento é autorizada pela posse do token de edição.

---

## Decisões Globais (ADRs)

| # | Título | Data | Status | Link |
|---|--------|------|--------|------|
| 001 | Exposição da aplicação via Service LoadBalancer, em HTTP, sem domínio | 2026-12-14 | aceito | [adrs/001-exposicao-via-service-loadbalancer-http.md](adrs/001-exposicao-via-service-loadbalancer-http.md) |
| 002 | Postgres acessível apenas pelo cluster DOKS, pela rede privada da VPC | 2026-12-14 | aceito | [adrs/002-postgres-acessivel-apenas-pelo-cluster.md](adrs/002-postgres-acessivel-apenas-pelo-cluster.md) |
| 003 | Schema criado pela aplicação ao subir (`create_all`), sem migration versionada | 2026-12-14 | aceito | [adrs/003-schema-criado-pela-aplicacao-no-startup.md](adrs/003-schema-criado-pela-aplicacao-no-startup.md) |
| 004 | Versionamento SemVer da imagem por tag git, com incremento automático de minor | 2026-12-15 | aceito | [adrs/004-versionamento-semver-da-imagem.md](adrs/004-versionamento-semver-da-imagem.md) |
