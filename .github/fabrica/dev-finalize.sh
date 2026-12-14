#!/usr/bin/env bash
# Passo final do agente de dev, sem IA. Variáveis: ISSUE, GH_TOKEN (etique-dev), APP_SLUG,
# RESULT (JSON do Claude), CLAUDE_OUTCOME, RUN_URL.
# - implemented + mudanças válidas → branch feat/issue-N-<slug>, commit, push, PR para develop
# - spec_gap → comenta as perguntas, aplica spec-gap
# - qualquer outra coisa → comenta e aplica needs-human
set -euo pipefail

RESULT="${RESULT:-}"
jq -e 'type == "object"' <<<"$RESULT" >/dev/null 2>&1 || RESULT='{}'
field() { jq -r --arg k "$1" '.[$k] // empty' <<<"$RESULT"; }
STATUS="$(field status)"
SUMMARY="$(field summary)"
TESTS="$(field tests)"

# Mensagem de erro do Claude (só o campo "result" do resumo final, sem conteúdo de tools).
CLAUDE_ERROR=""
if [[ -n "${EXEC_FILE:-}" && -f "$EXEC_FILE" ]]; then
  CLAUDE_ERROR="$(jq -r '[.[]? | select(.type == "result" and .is_error == true) | .result // .subtype] | last // empty' "$EXEC_FILE" 2>/dev/null | head -c 500 || true)"
fi

devolver() {  # $1 = label, $2 = texto
  gh issue edit "$ISSUE" --remove-label in-progress --add-label "$1" || true
  gh issue comment "$ISSUE" --body "$2

_Execução: ${RUN_URL}_"
}

if [[ "$STATUS" == "spec_gap" ]]; then
  QUESTIONS="$(jq -r '.questions // [] | map("- " + .) | join("\n")' <<<"$RESULT")"
  devolver spec-gap "🔎 **Spec incompleta**: o agente de dev parou antes de implementar.

${SUMMARY}

${QUESTIONS}

Atualize a spec e aplique \`ready-for-dev\` de novo."
  exit 0
fi

if [[ "$STATUS" != "implemented" ]]; then
  devolver needs-human "⚠️ **O agente de dev não concluiu** (resultado: \`${STATUS:-sem resposta}\`, passo do Claude: \`${CLAUDE_OUTCOME}\`).

${SUMMARY:-Sem resumo do Claude.}
${CLAUDE_ERROR:+
Erro informado pelo Claude: \`${CLAUDE_ERROR}\`}"
  exit 0
fi

git add -A
if git diff --cached --quiet; then
  devolver needs-human "⚠️ O agente disse que implementou, mas não há mudança nos arquivos.

${SUMMARY}"
  exit 0
fi

# Arquivos que o agente nunca altera (o app nem tem permissão de Workflows).
PROIBIDOS="$(git diff --cached --name-only | grep -E '^(\.github/|\.claude/|\.mcp\.json$|fabrica-task/)' || true)"
if [[ -n "$PROIBIDOS" ]]; then
  devolver needs-human "⛔ O agente alterou arquivos protegidos; nada foi enviado:
\`\`\`
${PROIBIDOS}
\`\`\`"
  exit 0
fi

TITLE="$(gh issue view "$ISSUE" --json title --jq .title)"
SLUG="$(printf '%s' "$TITLE" | iconv -f utf-8 -t ascii//TRANSLIT 2>/dev/null | tr 'A-Z' 'a-z' | tr -cs 'a-z0-9' '-' | sed 's/^-*//' | cut -c1-40 | sed 's/-*$//')"
BRANCH="feat/issue-${ISSUE}-${SLUG:-task}"
if git ls-remote --exit-code --heads origin "$BRANCH" >/dev/null 2>&1; then
  BRANCH="${BRANCH}-r${GITHUB_RUN_NUMBER}"
fi

BOT="${APP_SLUG}[bot]"
BOT_ID="$(gh api "/users/${BOT}" --jq .id)"
git config user.name "$BOT"
git config user.email "${BOT_ID}+${BOT}@users.noreply.github.com"

git switch -c "$BRANCH"
git commit -q -m "$(printf '%s\n\nRefs #%s\n\n%s' "$TITLE" "$ISSUE" "$SUMMARY")"
git push -q origin "HEAD:refs/heads/${BRANCH}"

LABELS="$(gh issue view "$ISSUE" --json labels --jq '[.labels[].name | select(test("^(type|risk|size):"))] | join(",")')"
BODY="$(cat <<MD
Closes #${ISSUE}

## O que foi feito
${SUMMARY}

## Testes
${TESTS:-(não informado)}

---
_PR aberto pelo agente de dev da fábrica. Execução: ${RUN_URL}_
MD
)"
PR_URL="$(gh pr create --base develop --head "$BRANCH" --title "$TITLE" --body "$BODY" ${LABELS:+--label "$LABELS"})"
gh issue comment "$ISSUE" --body "🚧 PR aberto: ${PR_URL}"
echo "PR: $PR_URL"
