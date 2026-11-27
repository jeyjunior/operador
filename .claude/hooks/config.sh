#!/usr/bin/env bash
# Configuração da operação ("## Configurações" de operacao/docs/operacao.md), o leitor único do kit.
# Uso: bash .claude/hooks/config.sh valor <chave>   (o valor; sai 1 quando a linha não existe)
#      bash .claude/hooks/config.sh resumo          (todas numa linha, com o padrão do que falta)
#      bash .claude/hooks/config.sh modelos         (as linhas da tabela do setup de modelos)
#      bash .claude/hooks/config.sh hook            (SessionStart e UserPromptSubmit: entrega ao gerente
#                                                   a configuração ao abrir e de novo quando ela muda)

source "$(dirname "${BASH_SOURCE[0]}")/comum.sh"

OPERACAO_MD="$RAIZ/$PASTA_OPERACAO/docs/operacao.md"
FERRAMENTAS_MD="$RAIZ/$PASTA_OPERACAO/docs/ferramentas.md"
CHAVES=("clear|não" "truth|não" "Cartões em paralelo|não" "Subagentes|app" "Ordem das contas|vazia"
  "Se a CLI falhar|perguntar" "Modelos|padrão" "Conferência|ask")

resumo() {
  local par chave padrao valor linha=""
  for par in "${CHAVES[@]}"; do
    chave=${par%%|*}
    padrao=${par#*|}
    valor=$(config_valor "$chave") || valor="$padrao (padrão)"
    [ -n "$valor" ] || valor="vazia"
    linha+="${linha:+ · }$chave: $valor"
  done
  printf '%s\n' "$linha"
}

modelos() {
  local linhas
  linhas=$(secao_do_arquivo "$OPERACAO_MD" Configura | grep -E '^[[:space:]]*\|' || true)
  [ -n "$linhas" ] || linhas=$(secao_do_arquivo "$FERRAMENTAS_MD" Motores | grep -E '^[[:space:]]*\|' || true)
  printf '%s\n' "$linhas" | grep -viE '^[[:space:]]*\|[[:space:]]*tipo[[:space:]]*\||^[[:space:]]*\|[[:space:]-]*\|' || true
}

assinatura() {
  { secao_do_arquivo "$OPERACAO_MD" Configura; secao_do_arquivo "$FERRAMENTAS_MD" Motores; } | cksum | cut -d' ' -f1
}

motores_antigo() {
  secao_do_arquivo "$FERRAMENTAS_MD" Motores | grep -qiE '^[[:space:]]*-?[[:space:]]*(subagentes|modelos)[[:space:]]*:'
}

hook() {
  local entrada evento sessao estado atual core contexto aviso=""
  entrada=$(cat)
  [ "${OPERADOR_PAPEL:-}" = sub ] && return 0
  [ -f "$OPERACAO_MD" ] || return 0
  evento=$(printf '%s' "$entrada" | grep -oE '"hook_event_name"[[:space:]]*:[[:space:]]*"[A-Za-z]+"' | grep -oE '[A-Za-z]+"$' | tr -d '"')
  sessao=$(printf '%s' "$entrada" | grep -oE '"session_id"[[:space:]]*:[[:space:]]*"[^"]+"' | sed 's/.*"\([^"]*\)"$/\1/' | tr -cd 'A-Za-z0-9-')
  estado="${OPERADOR_ESTADO_CONFIG:-${TMPDIR:-/tmp}/operador-config}/${sessao:-sem-sessao}"
  mkdir -p "$(dirname "$estado")"
  atual=$(assinatura)
  case "$evento" in
    SessionStart)
      printf '%s' "$atual" > "$estado"
      contexto="Configuração da operação, em $PASTA_OPERACAO/docs/operacao.md (\"## Configurações\"): $(resumo). Siga estes valores sem perguntar ao usuário o que já está configurado; antes de cada disparo de subagente e de cada conferência, leia de novo com bash .claude/hooks/config.sh resumo. Só o usuário muda a configuração (/operador-configurar)."
      if motores_antigo; then
        aviso="Operador: há configuração antiga em \"## Motores\" de $PASTA_OPERACAO/docs/ferramentas.md. Rode /operador-configurar para levá-la a \"## Configurações\"."
        contexto="$contexto $aviso"
        printf '{"systemMessage": "%s", "hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "%s"}}\n' "$(json_texto "$aviso")" "$(json_texto "$contexto")"
      else
        printf '{"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": "%s"}}\n' "$(json_texto "$contexto")"
      fi
      ;;
    UserPromptSubmit)
      if [ ! -f "$estado" ]; then printf '%s' "$atual" > "$estado"; return 0; fi
      [ "$(cat "$estado")" = "$atual" ] && return 0
      printf '%s' "$atual" > "$estado"
      core=$(bash "$(dirname "${BASH_SOURCE[0]}")/core.sh" texto gerente)
      contexto="O usuário mudou a configuração da operação. Vale a partir de agora, para o próximo disparo e para o resto da sessão: $(resumo)."
      if [ -n "$core" ]; then contexto="$contexto"$'\n\n'"Siga, a partir de agora, este core:"$'\n\n'"$core"
      else contexto="$contexto Nenhum módulo do core está ligado agora: deixe de seguir clear e truth."; fi
      printf '{"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": "%s"}}\n' "$(json_linhas "$contexto")"
      ;;
  esac
}

case "${1:-}" in
  valor) config_valor "${2:-}" ;;
  resumo) resumo ;;
  modelos) modelos ;;
  hook) hook ;;
  *) echo "uso: config.sh valor <chave> | resumo | modelos | hook" >&2; exit 2 ;;
esac
