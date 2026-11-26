#!/usr/bin/env bash

source "$(dirname "${BASH_SOURCE[0]}")/comum.sh"

OPERACAO_MD="$RAIZ/$PASTA_OPERACAO/docs/operacao.md"
CORE_KIT="$RAIZ/.claude/core"
CORE_OPERACAO="$RAIZ/$PASTA_OPERACAO/docs/core"
CABECALHO="# Core do Operador

Postura ligada pelo usuário em $PASTA_OPERACAO/docs/operacao.md (\"## Configurações\"). As regras do CLAUDE.md e as travas da operação vencem estes módulos; um comando chamado na mensagem (ex.: /brainstorm) manda no formato da resposta."

CONFIG=""
[ -f "$OPERACAO_MD" ] && CONFIG=$(<"$OPERACAO_MD")
LIGADOS=()
TEXTO=""

ligado() {
  local re="(^|"$'\n'")-[[:space:]]*$1:[[:space:]]*sim" r
  shopt -s nocasematch
  [[ $CONFIG =~ $re ]]
  r=$?
  shopt -u nocasematch
  return $r
}

ler_modulo() {
  local linha n=0 fm=0
  VALE=gerente
  CORPO=""
  while IFS= read -r linha || [ -n "$linha" ]; do
    linha=${linha%$'\r'}
    n=$((n + 1))
    if [ $n -eq 1 ] && [ "$linha" = "---" ]; then fm=1; continue; fi
    if [ $fm -eq 1 ]; then
      if [ "$linha" = "---" ]; then fm=0; continue; fi
      [[ ${linha,,} =~ ^vale-para:[[:space:]]*([a-z]+) ]] && VALE=${BASH_REMATCH[1]}
      continue
    fi
    CORPO+="$linha"$'\n'
  done < "$1"
}

montar() {
  local f nome arq
  local -A visto=()
  for f in "$CORE_KIT"/*.md "$CORE_OPERACAO"/*.md; do
    [ -f "$f" ] || continue
    nome=${f##*/}
    nome=${nome%.md}
    [[ $nome =~ ^[a-z0-9-]+$ ]] || continue
    [ -n "${visto[$nome]:-}" ] && continue
    visto[$nome]=1
    ligado "$nome" || continue
    arq="$CORE_OPERACAO/$nome.md"
    [ -f "$arq" ] || arq=$f
    ler_modulo "$arq"
    [ "$1" = todos ] && [ "$VALE" != todos ] && continue
    LIGADOS+=("$nome")
    TEXTO+=$'\n\n'"## $nome"$'\n\n'"${CORPO%$'\n'}"
  done
  [ ${#LIGADOS[@]} -gt 0 ] && TEXTO="$CABECALHO$TEXTO"
}

json_linhas() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\r'/}; s=${s//$'\t'/ }; s=${s//$'\n'/\\n}
  printf '%s' "$s"
}

case "${1:-}" in
  sessao)
    [ "${OPERADOR_PAPEL:-}" = sub ] && exit 0
    montar gerente
    [ ${#LIGADOS[@]} -gt 0 ] || exit 0
    printf -v resumo '%s + ' "${LIGADOS[@]}"
    printf '{"systemMessage": "%s", "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "%s"}}\n' \
      "$(json_texto "Operador: core ligado (${resumo% + }).")" "$(json_linhas "$TEXTO")"
    ;;
  subagente)
    montar todos
    [ ${#LIGADOS[@]} -gt 0 ] || exit 0
    printf '{"hookSpecificOutput": {"hookEventName": "SubagentStart", "additionalContext": "%s"}}\n' "$(json_linhas "$TEXTO")"
    ;;
  texto)
    montar "${2:-gerente}"
    [ ${#LIGADOS[@]} -gt 0 ] && printf '%s\n' "$TEXTO"
    ;;
  *)
    echo "uso: core.sh sessao | subagente | texto [gerente|todos]" >&2
    exit 2
    ;;
esac
exit 0
