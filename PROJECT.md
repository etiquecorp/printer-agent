# PROJECT.md — etique-printer-agent (Agente de Impressão Etiquê)

Fatos sobre este sistema. Lido pelo bot de triagem e pelo agente de desenvolvimento.
Atualize no mesmo PR que mudar o que está escrito aqui.

## O que é
App desktop instalado no computador do restaurante. O usuário faz login com a conta Etiquê e escolhe o local daquele computador; o agente se registra no local, fica escutando pedidos de impressão da API por WebSocket e os repassa para uma impressora térmica Zebra local, via Zebra Browser Print.
Repo **público**: nunca coloque segredos, URLs internas ou dados de clientes em código, issues ou commits.

## Stack
- Electron + electron-vite; electron-builder (instaladores); electron-updater (atualização automática)
- Processo principal (Node/TypeScript) e renderer (React + TypeScript)
- UI: Tailwind CSS 4, Radix UI via shadcn, TanStack Query, React Hook Form + Zod, Zustand, ky
- WebSocket: `ws`
- Node 22+
- Testes: **não há testes automatizados**. A validação é `npm run lint` e `npm run typecheck` (é o que o CI `fabrica-ci` roda)
- Distribuição: instalador Windows gerado no GitHub Actions. `build.yml` roda em tags `v*`; `release.yml` é manual (`workflow_dispatch`, com escolha do tipo de bump). Os workflows de build/release não rodam em merge. Confirme com o Igor antes de mexer em CI/release

## Estrutura
- `src/main/`: processo principal
  - `src/main/agent/`: núcleo do agente: `ws-client.ts` (conexão com a API), `browser-print.ts` (Zebra Browser Print), `runtime.ts`, `settings-store.ts`, `token-store.ts`, `logger.ts`
- `src/preload/`: ponte segura entre main e renderer
- `src/renderer/src/`: interface (React), com `features/` (`auth`, `dashboard`, `device`, `location`), `components/`, `shared/`, `lib/`
- `build/`, `resources/`, `electron-builder.yml`: empacotamento

## Fluxo de branches
- `develop` recebe os PRs (a fábrica faz merge automático lá); `main` só recebe PR `develop` → `main`, feito pelo Igor. O release (`release.yml`) continua manual, a partir da `main`. Não é publicado pelo Easypanel: a distribuição é pelo instalador (GitHub Releases).

## Convenções
- O renderer não acessa Node diretamente: tudo passa pelo preload
- Configurações do usuário (URL da API, padrão `http://localhost:8080`; URL do Browser Print, padrão `http://localhost:9100`) ficam no settings store; token no token store
- Formatação com Prettier e lint com ESLint (`@electron-toolkit`)

## Módulos
| Módulo | Responsabilidade | Pontos de atenção |
|---|---|---|
| agent/ws-client | Canal WebSocket com a API, recebe jobs de impressão | Reconexão; contrato com `infrastucture/ws` do backend |
| agent/browser-print | Envia ZPL para a impressora via Browser Print | Depende do Browser Print rodando na máquina |
| agent/token-store, settings-store | Persistência local de credencial e configurações | Credencial: risco alto |
| renderer/auth | Login | |
| renderer/location | Escolha do local / registro do dispositivo | |
| renderer/device, dashboard | Status do dispositivo e da impressora | |

## Glossário
| Termo | Significado no sistema |
|---|---|
| Agente | Este app, instalado no computador da loja |
| Local | Unidade do restaurante à qual o computador fica pareado |
| Browser Print | Driver local da Zebra que expõe as impressoras via HTTP |
| ZPL | Linguagem de impressão da Zebra; o ZPL da etiqueta vem pronto do backend |

## Decisões (ADRs)
- A geração do ZPL fica no backend (`LabelZplService`); o agente só transporta e imprime.

## Integrações externas
- API Etiquê (`etiquecorp/service`): autenticação, registro do dispositivo e WebSocket de impressão
- Zebra Browser Print (local)
- GitHub Releases (distribuição e auto-update)
