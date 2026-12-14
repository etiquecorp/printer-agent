# Fábrica Etiquê: agentes no GitHub Actions (printer-agent)

Mesma fábrica do `etiquecorp/service` (veja o README de lá), adaptada para este repositório.
Não há testes automatizados: o CI é `npm run lint` + `npm run typecheck`.

| Workflow | Gatilho | Identidade | O que faz |
|---|---|---|---|
| `fabrica-ci.yml` | PR para develop/main, push na develop | GITHUB_TOKEN (leitura) | `npm ci` + `npm run lint` + `npm run typecheck` (job `ci`) |
| `fabrica-dev.yml` | label `ready-for-dev` em issue aberta, sem `needs-human`/`risk:high` | app **etique-dev** | Claude implementa; `dev-finalize.sh` abre o PR para `develop` com `Closes #N` |
| `fabrica-review.yml` | PR para develop (só deste repo, sem fork) | app **etique-reviewer** | Claude revisa diff × spec e aprova ou pede mudança |
| `fabrica-dev-fix.yml` | revisor pede mudança num PR do etique-dev | app **etique-dev** | Claude corrige na mesma branch; máximo 2 rodadas |
| `fabrica-ci-fix.yml` | CI falha num PR do etique-dev | app **etique-dev** | Claude lê o log e corrige; máximo 2 rodadas |
| `fabrica-develop-vermelha.yml` | CI falha num push na develop | app **etique-dev** | Abre issue de bug com `ready-for-dev` |
| `fabrica-merge.yml` | review enviada / CI concluído | app **etique-reviewer** | Merge squash na `develop` (com `FABRICA_AUTO_MERGE=true`) |
| `fabrica-alerta.yml` | falha repetida de agente, `needs-human`/`spec-gap`/`risk:high`, aprovação | app **etique-dev** | Comenta na issue de alertas do **service** (prefixo `[printer-agent]`); o poller do VPS manda pro WhatsApp |
| `fabrica-labels.yml` | chegada na develop / manual | GITHUB_TOKEN | Cria as labels da fábrica |

## Secrets do repositório
`CLAUDE_CODE_OAUTH_TOKEN`, `DEV_APP_ID`, `DEV_APP_PRIVATE_KEY`, `REVIEWER_APP_ID`, `REVIEWER_APP_PRIVATE_KEY`
(os mesmos valores do service). Variável `FABRICA_AUTO_MERGE=true` para o merge automático na develop.

## Proteções
- O Claude só edita arquivos e roda os scripts npm de validação; não instala pacotes.
- Os scripts finais recusam mudanças em `.github/`, `.claude/`, `.mcp.json`.
- A `main` é só do Igor; a fábrica só faz merge na `develop`.
