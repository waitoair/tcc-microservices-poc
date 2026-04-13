# TCC — Migração Parcial de Monólito para Microsserviços com Comunicação Assíncrona Orientada a Eventos

Protótipo experimental desenvolvido como parte do Trabalho de Conclusão de Curso (TCC) de pós-graduação em Engenharia de Software.

## Proposta

O trabalho investiga, por meio de um protótipo funcional, os impactos arquiteturais da migração parcial de um sistema monolítico para uma arquitetura baseada em microsserviços utilizando comunicação assíncrona orientada a eventos.

A tese central é que a adoção de microsserviços com mensageria assíncrona pode reduzir o acoplamento estrutural de aplicações monolíticas e permitir maior flexibilidade na evolução de sistemas complexos.

## Arquitetura

```
┌─────────────────────────────────┐
│         Monolith (Rails)        │
│                                 │
│  POST /expenses ──────────────► │──► expense.created.v1  ─┐
│                                 │                          │
│  Sidekiq (cron diário) ───────► │──► audit.batch_ready.v1 ┤
└─────────────────────────────────┘                          │
                                                             ▼
                                               ┌─────────────────────┐
                                               │      RabbitMQ       │
                                               │  (domain_events)    │
                                               └──────────┬──────────┘
                                                          │
                                                          ▼
                                          ┌───────────────────────────┐
                                          │    Fraud Service (Rails)  │
                                          │                           │
                                          │  fraud_worker (consumer)  │
                                          │  ├─ scoring de risco      │
                                          │  └─ persiste Alert        │
                                          │                           │
                                          │  [postgres_fraud]         │
                                          │  tabela: alerts           │
                                          └───────────────────────────┘
```

### Eventos de domínio

| Routing Key | Publicado por | Consumido por | Descrição |
|---|---|---|---|
| `expense.created.v1` | Monolith (controller) | Fraud Worker | Despesa criada em tempo real |
| `audit.batch_ready.v1` | Monolith (Sidekiq cron) | Fraud Worker | Lote diário de auditoria |

### Serviços

| Serviço | Porta | Descrição |
|---|---|---|
| `monolith` | 3000 | Aplicação Rails principal |
| `monolith_sidekiq` | — | Worker Sidekiq (cron de auditoria) |
| `fraud_service` | 3001 | Microsserviço Rails (API) |
| `fraud_worker` | — | Consumer RabbitMQ do fraud_service |
| `rabbitmq` | 5672 / 15672 | Message broker (UI em :15672) |
| `postgres_monolith` | 5432 | Banco isolado do monolith |
| `postgres_fraud` | 5433 | Banco isolado do fraud_service |
| `redis` | 6379 | Cache e fila do Sidekiq |

## Pré-requisitos

- [Docker](https://docs.docker.com/get-docker/) >= 24
- [Docker Compose](https://docs.docker.com/compose/) >= 2

## Setup

```bash
# 1. Clone o repositório
git clone https://github.com/<usuario>/<repositorio>.git
cd <repositorio>

# 2. Configure as variáveis de ambiente
cp .env.example .env
# As credenciais padrão do .env.example funcionam diretamente para desenvolvimento

# 3. Suba todos os serviços
docker compose up --build
```

Aguarde todos os serviços iniciarem. O RabbitMQ e os bancos de dados sobem primeiro (healthchecks configurados).

## Executando o Experimento

### Passo 1 — Carregar dados base

```bash
docker compose exec monolith bin/rails db:seed
```

Cria 5 motoristas, 5 veículos, 4 estabelecimentos e 50 despesas de amostra.

### Passo 2 — Gerar massa de dados

```bash
docker compose exec monolith bin/rails data:generate
```

Gera 1.500 despesas distribuídas nos últimos 7 dias, simulando volume real.

### Passo 3 — Disparar evento de auditoria batch

```bash
docker compose exec monolith bin/rails audit:dispatch_today
```

Publica o evento `audit.batch_ready.v1` no RabbitMQ com todas as despesas do dia. O `fraud_worker` consome o evento, aplica scoring de risco e persiste os alertas no banco do fraud_service.

> O cron automático executa diariamente às 06h. Use `audit:dispatch` para processar o dia anterior.

### Passo 4 — Verificar o fluxo em tempo real

Em um terminal separado, acompanhe os logs do worker enquanto os eventos são processados:

```bash
docker compose logs -f fraud_worker
```

Você verá linhas como:
```
INFO received routing_key=audit.batch_ready.v1 event_id=... latency_ms=12.3
INFO alert_saved id=1 expense_id=42 risk_score=0.6 status=open
INFO processed event_id=... alerts_created=87 consumer_elapsed_ms=145.2
```

### Passo 5 — Coletar métricas

```bash
docker compose exec fraud_service bin/rails metrics:report
```

Exibe o relatório completo com totais, distribuição de risco e alertas por período.

### Passo 6 — Testar o fluxo de tempo real

Crie uma despesa via HTTP para ver o evento `expense.created.v1` sendo processado individualmente:

```bash
# Obtenha IDs válidos do banco
docker compose exec monolith bin/rails runner "puts Driver.first.id"
docker compose exec monolith bin/rails runner "puts Vehicle.first.id"
docker compose exec monolith bin/rails runner "puts Merchant.first.id"

# Publique uma despesa (substitua os IDs)
curl -X POST http://localhost:3000/expenses \
  -H "Content-Type: application/json" \
  -d '{
    "expense": {
      "driver_id": 1,
      "vehicle_id": 1,
      "merchant_id": 1,
      "kind": "credit_card",
      "amount_cents": 120000,
      "currency": "BRL",
      "expense_occurred_at": "2026-04-13T10:00:00-03:00"
    }
  }'
```

## Lógica de Scoring de Risco

O fraud_service aplica regras simples e determinísticas sobre cada despesa:

| Condição | Pontuação |
|---|---|
| `amount_cents` > 100.000 (R$ 1.000) | +0.6 |
| `amount_cents` > 50.000 (R$ 500) | +0.4 |
| `kind == "credit_card"` | +0.2 |

- Score >= 0.5 → `status: open` (alerta ativo)
- Score < 0.5 → `status: ignored` (registrado, sem ação)

## Métricas Coletadas

| Métrica | Como coletar |
|---|---|
| Latência end-to-end (publicação → consumo) | `docker compose logs fraud_worker` — campo `latency_ms` |
| Tempo de processamento por evento | `docker compose logs fraud_worker` — campo `consumer_elapsed_ms` |
| Tempo de simulação de carga (heavy_work) | `docker compose logs fraud_worker` — campo `heavy_ms` |
| Total de alertas gerados | `bin/rails metrics:report` |
| Distribuição por status (open/ignored) | `bin/rails metrics:report` |
| Distribuição por faixa de risk_score | `bin/rails metrics:report` |
| Alertas por período | `bin/rails metrics:report` |

## Evidências de Desacoplamento Arquitetural

- O monolith **não conhece** a existência do fraud_service (nenhuma chamada HTTP direta)
- O fraud_service **não acessa** o banco do monolith (bancos completamente isolados)
- A comunicação ocorre **exclusivamente** via RabbitMQ com eventos JSON estruturados
- O fraud_worker pode ser parado e reiniciado **sem afetar** o monolith (resiliência)
- Os eventos ficam na fila do RabbitMQ enquanto o worker está offline (durabilidade)

## Tecnologias

| Tecnologia | Versão | Papel |
|---|---|---|
| Ruby on Rails | 8.0 | Monolith e fraud_service |
| RabbitMQ | 3 | Message broker assíncrono |
| Bunny | 2.24 | Cliente AMQP (Ruby) |
| Sidekiq | — | Job scheduler do monolith |
| PostgreSQL | 16 | Bancos de dados isolados |
| Docker Compose | 2 | Orquestração do ambiente |
