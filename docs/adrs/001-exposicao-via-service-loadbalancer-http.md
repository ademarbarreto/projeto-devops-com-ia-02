---
adr_number: "001"
status: aceito
created: 2026-12-14
supersedes: ""
superseded_by: ""
---

# ADR 001: Exposição da aplicação via Service LoadBalancer, em HTTP, sem domínio

## Contexto

O `encontros-tech` roda num cluster DOKS (DigitalOcean Kubernetes) e precisa ser acessível pela
internet. O projeto é **didático**, sem objetivo de produção, com economia como restrição. Não há
domínio próprio disponível nem exigência de criptografia no acesso do usuário.

## Alternativas Consideradas

- **Ingress Controller + domínio próprio + TLS (cert-manager)** — padrão de produção, com HTTPS e
  roteamento por host/caminho. Custa domínio e DNS, e acrescenta componentes no cluster para instalar
  e operar; complexidade sem retorno num contexto didático.
- **Service `type: LoadBalancer`, acesso pelo IP** — um único recurso Kubernetes; a DigitalOcean
  provisiona o Load Balancer sozinha. Sem TLS e sem nome amigável.

## Decisão

A aplicação é exposta por um Service `type: LoadBalancer`, acessada em **HTTP pelo IP público**
atribuído pela DigitalOcean. Não há Ingress, domínio nem certificado. Pesou a simplicidade num
ambiente didático: a exposição se resolve com um recurso só.

## Consequências

- **Positivas:** nenhum componente extra no cluster; nenhuma dependência de DNS ou emissão de
  certificado.
- **Negativas:** o tráfego entre usuário e Load Balancer **não é criptografado** — inclusive dados de
  formulário e o token de edição dos eventos. O IP muda se o Service for recriado.
- **Neutras / trade-offs aceitos:** cada Service LoadBalancer provisiona um Load Balancer da
  DigitalOcean, cobrado à parte. Adotar HTTPS ou domínio no futuro exige um ADR novo que substitua
  este.
