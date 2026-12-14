#!/usr/bin/env bash
# Passo final do ciclo de correção, sem IA. Variáveis: PR, HEAD_REF, ISSUE, ROUND, GH_TOKEN (etique-dev),
# APP_SLUG, RESULT (JSON do Claude), CLAUDE_OUTCOME, EXEC_FILE, RUN_URL, KIND (review ou ci; padrão review).
# - fixed + mudanças válidas → commit e push na branch do PR (dispara CI e revisor de novo)
# - from_develop (só KIND=ci) → atualiza a branch com a develop, se estiver atrás; senão needs-human
# - disagree / failed / sem mudança → comenta no PR e aplica needs-human
set -euo pipefail
export HUSKY=0

RESULT="${RESULT:-}"
jq -e 'type == "object"' <<<"$RESULT" >/dev/null 2>&1 || RESULT='{}'
field() { jq -r --arg k "$1" '.[$k] // empty' <<<"$RESULT"; }
STATUS="$(field status)"
SUMMARY="$(field summary)"
TESTS="$(field tests)"
KIND="${KIND:-review}"
if [[ "$KIND" == "ci" ]]; then ASSUNTO="Correções do CI"; else ASSUNTO="Correções da review"; fi

CLAUDE_ERROR=""
if [[ -n "${EXEC_FILE:-}" && -f "$EXEC_FILE" ]]; then
  CLAUDE_ERROR="$(jq -r '[.[]? | select(.type == "result" and .is_error == true) | .result // .subtype] | last // empty' "$EXEC_FILE" 2>/dev/null | head -c 500 || true)"
fi

humano() {  # $1 = texto
  gh pr edit "$PR" --add-label needs-human || true
  [[ -n "${ISSUE:-}" ]] && gh issue edit "$ISSUE" --add-label needs-human || true
  gh pr comment "$PR" --body "$1

_Rodada ${ROUND}. Execução: ${RUN_URL}_"
}

if [[ "$STATUS" == "disagree" ]]; then
  humano "🤔 **O agente de dev discorda da review** e não alterou o código:

${SUMMARY}"
  exit 0
fi

if [[ "$KIND" == "ci" && "$STATUS" == "from_develop" ]]; then
  # A falha não vem do PR: se a branch está atrás da develop, atualiza (o push roda o CI de novo).
  if [[ "$(git rev-list --count HEAD..origin/develop)" -gt 0 ]] &&
     gh api -X PUT "repos/${GITHUB_REPOSITORY}/pulls/${PR}/update-branch" -f expected_head_sha="$(git rev-parse HEAD)" >/dev/null; then
    gh pr comment "$PR" --body "🔄 **A falha do CI não vem deste PR** e a branch estava atrás da develop: atualizei a branch para o CI rodar de novo.

${SUMMARY}

_Execução: ${RUN_URL}_"
    exit 0
  fi
  humano "⚠️ **O agente acha que a falha do CI não vem deste PR**, mas a branch já está em dia com a develop:

${SUMMARY}"
  exit 0
fi

if [[ "$STATUS" != "fixed" ]]; then
  humano "⚠️ **O agente de dev não concluiu a correção** (resultado: \`${STATUS:-sem resposta}\`, passo do Claude: \`${CLAUDE_OUTCOME}\`).

${SUMMARY:-Sem resumo do Claude.}${CLAUDE_ERROR:+

Erro informado pelo Claude: \`${CLAUDE_ERROR}\`}"
  exit 0
fi

git add -A
if git diff --cached --quiet; then
  humano "⚠️ O agente disse que corrigiu, mas não há mudança nos arquivos.

${SUMMARY}"
  exit 0
fi

PROIBIDOS="$(git diff --cached --name-only | grep -E '^(\.github/|\.claude/|\.mcp\.json$|fabrica-task/)' || true)"
if [[ -n "$PROIBIDOS" ]]; then
  humano "⛔ O agente alterou arquivos protegidos; nada foi enviado:
\`\`\`
${PROIBIDOS}
\`\`\`"
  exit 0
fi

BOT="${APP_SLUG}[bot]"
BOT_ID="$(gh api "/users/${BOT}" --jq .id)"
git config user.name "$BOT"
git config user.email "${BOT_ID}+${BOT}@users.noreply.github.com"
git commit -q -m "$(printf '%s (rodada %s)\n\n%s' "$ASSUNTO" "$ROUND" "$SUMMARY")"
git push -q origin "HEAD:refs/heads/${HEAD_REF}"

gh pr comment "$PR" --body "🔧 **${ASSUNTO} (rodada ${ROUND})**

${SUMMARY}

**Testes:** ${TESTS:-(não informado)}

_Execução: ${RUN_URL}_"
