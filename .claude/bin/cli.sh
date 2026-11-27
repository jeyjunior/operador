#!/usr/bin/env bash
# Roda papéis do kit pela CLI do Claude Code (claude -p, escondido), fora da sessão do gerente, numa conta escolhida.
# Uso: bash .claude/bin/cli.sh contas                        (contas encontradas e se estão logadas)
#      bash .claude/bin/cli.sh conta <nome> status
#      bash .claude/bin/cli.sh conta <nome> pasta            (pasta de login da conta)
#      bash .claude/bin/cli.sh conta <nome> mcp              (MCPs que a conta enxerga e se estão conectados)
#      bash .claude/bin/cli.sh conta <nome> rodar <analista|conferente|geral> [--model M] [--effort E] [ferramenta...] < prompt
#      bash .claude/bin/cli.sh auto conta                     (a conta que o modo automático usaria agora)
#      bash .claude/bin/cli.sh auto rodar <papel> [...] < prompt   (primeira conta logada da Ordem; no limite, login ou
#                                                          cobrança, passa à próxima se o papel não gravou nada)
#      bash .claude/bin/cli.sh regras | instrucoes <papel>   (o que a chamada recebe, para conferir)
# Saída: 0 ok (a resposta do papel), 1 outro erro, 2 uso, 3 conta indisponível, 4 limite, 5 login, 6 cobrança.
# Ordem do automático: só as contas de "- Ordem das contas:" da configuração; vazia, o automático recusa (saída 3).
# A conta é uma pasta de login: "- Pasta da conta <nome>:" em "## Configurações" de operacao/docs/operacao.md
# (lida por .claude/hooks/config.sh); sem a linha, ~/.claude-<nome> (e "claude" é ~/.claude). Nada é gravado na pasta de login.

set -u
GLOBAL="${OPERADOR_PASTA_GLOBAL:-$HOME/.claude}"
CASA="${OPERADOR_PASTA_CONTAS:-$HOME}"
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
CONTA=""
PASTA_LOGIN=""

configuracao() {
  [ -f "$RAIZ/.claude/hooks/config.sh" ] || return 1
  CLAUDE_PROJECT_DIR="$RAIZ" bash "$RAIZ/.claude/hooks/config.sh" valor "$1" 2>/dev/null
}

pasta_salva() {
  configuracao "pasta da conta $1" || true
}

normalizar() {
  local c="${1/#\~/$HOME}"
  if command -v cygpath >/dev/null 2>&1; then cygpath -u "$c"; else printf '%s' "$c"; fi
}

pasta_padrao() {
  if [ "$1" = claude ]; then echo "$CASA/.claude"; else echo "$CASA/.claude-$1"; fi
}

escolher_conta() {
  local salva
  CONTA=${1:-}
  [[ $CONTA =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "conta: nome em minúsculas, como conta1 (veja cli.sh contas)" >&2; exit 2; }
  salva=$(pasta_salva "$CONTA")
  PASTA_LOGIN=$(normalizar "${salva:-$(pasta_padrao "$CONTA")}")
}

# O processo herda variáveis da sessão do app (sessão, conectores, pasta de login); sem limpar, a CLI se mistura com ela.
limpo() {
  local fora=() v
  for v in $(env | grep -oE '^(CLAUDE|ANTHROPIC|MCP_)[A-Za-z0-9_]*'); do fora+=(-u "$v"); done
  env "${fora[@]}" CLAUDE_CONFIG_DIR="$PASTA_LOGIN" "$@"
}

status() {
  command -v claude >/dev/null 2>&1 && [ -d "$PASTA_LOGIN" ] || { echo ausente; return; }
  command -v jq >/dev/null 2>&1 || { echo sem-jq; return; }
  [ "$(limpo claude auth status 2>/dev/null | jq -r '.loggedIn // false')" = true ] && echo ok || echo sem-login
}

# Regras do kit e da operação (settings.local.json) sem "ask" (o modo -p não pergunta: "ask" vira negação),
# somadas aos hooks da operação (settings.local.json) e aos hooks globais do usuário.
regras() {
  local globais='{}' local_op='{}'
  [ -f "$GLOBAL/settings.json" ] && globais=$(jq '.hooks // {}' "$GLOBAL/settings.json")
  [ -f "$RAIZ/.claude/settings.local.json" ] && local_op=$(jq '{permissions: (.permissions // {}), hooks: (.hooks // {})}' "$RAIZ/.claude/settings.local.json")
  jq -c --argjson g "$globais" --argjson l "$local_op" '
    del(.permissions.ask)
    | .permissions.deny = ((.permissions.deny // []) + ($l.permissions.deny // []))
    | .permissions.allow = ((.permissions.allow // []) + ($l.permissions.allow // []))
    | .hooks = reduce (($l.hooks // {}), $g) as $h ((.hooks // {}); reduce ($h | keys[]) as $k (.; .[$k] = ((.[$k] // []) + $h[$k])))
  ' "$RAIZ/.claude/settings.json"
}

# A chamada roda sem as configurações do projeto, e com isso o Claude não carrega nenhum CLAUDE.md: vão todos aqui.
instrucoes() {
  local papel=$1 f core=""
  for f in "$GLOBAL/CLAUDE.md" "$RAIZ/CLAUDE.md" "$RAIZ"/.claude/rules/*.md; do
    [ -f "$f" ] && printf '\n# Instruções de %s\n\n%s\n' "$f" "$(cat "$f")"
  done
  [ -f "$RAIZ/.claude/hooks/core.sh" ] && core=$(CLAUDE_PROJECT_DIR="$RAIZ" bash "$RAIZ/.claude/hooks/core.sh" texto todos)
  [ -n "$core" ] && printf '\n%s\n' "$core"
  case "$papel" in
    analista|conferente) printf '\n# Seu papel\n\n%s\n' "$(awk 'f>=2{print} /^---$/{f++}' "$RAIZ/.claude/agents/operador-sub-$papel.md")" ;;
    *) printf '\n# Seu papel\n\nVocê é um papel de fluxo do kit Operador. O texto do papel vem no pedido do gerente.\n' ;;
  esac
  printf '\nVocê roda como subagente do gerente, numa sessão sem usuário: não pergunte, não espere resposta. Se algo fugir do pedido, pare e devolva.\n'
}

PAPEL=""
MOTOR=()
EXTRAS=()
PROMPT=""

preparar() {
  PAPEL=${1:-}
  shift || true
  case "$PAPEL" in
    analista|conferente|geral) ;;
    executor) echo "o executor roda no app, como subagente do gerente" >&2; exit 2 ;;
    *) echo "papel: analista, conferente ou geral" >&2; exit 2 ;;
  esac
  while [ $# -gt 0 ]; do
    case "$1" in
      --model|--effort) [ -n "${2:-}" ] || { echo "$1 sem valor" >&2; exit 2; }; MOTOR+=("$1" "$2"); shift 2 ;;
      *) break ;;
    esac
  done
  EXTRAS=("$@")
  PROMPT=$(mktemp)
  trap 'rm -f "$PROMPT" "${MARCA:-}"' EXIT
  cat > "$PROMPT"
}

tipo_do_erro() {
  local t
  t=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  if grep -Eq "can't use your claude subscription|payment|billing|credit balance|extra usage" <<< "$t"; then echo pagamento
  elif grep -Eq 'not logged in|/login|authenticat|oauth|invalid api key|\b401\b' <<< "$t"; then echo login
  elif grep -Eq 'usage limit|limit reached|hit your limit|rate.?limit|session limit|weekly limit|\b429\b' <<< "$t"; then echo limite
  else echo outro; fi
}

codigo_do_tipo() {
  case "$1" in limite) echo 4 ;; login) echo 5 ;; pagamento) echo 6 ;; *) echo 1 ;; esac
}

# O código de saída do claude -p não vale no limite (sai 0): quem decide é o is_error do JSON.
rodar_na_conta() {
  local situacao mcp=() saida erro texto tipo codigo
  situacao=$(status)
  [ "$situacao" = ok ] || { echo "conta $CONTA indisponível: $situacao" >&2; return 3; }
  cd "$RAIZ" || return 1
  [ -f .mcp.json ] && mcp=(--mcp-config .mcp.json)
  erro=$(mktemp)
  saida=$(limpo OPERADOR_PAPEL=sub claude -p --output-format json --setting-sources user --settings "$(regras)" "${mcp[@]}" "${MOTOR[@]}" \
    --append-system-prompt "$(instrucoes "$PAPEL")" \
    --allowedTools Read Glob Grep WebSearch WebFetch "Edit(/operacao/cartoes/**)" "${EXTRAS[@]}" < "$PROMPT" 2> "$erro")
  codigo=$?
  if [ "$(jq -r 'if type == "object" then (.is_error | tostring) else "x" end' <<< "$saida" 2>/dev/null)" = false ]; then
    rm -f "$erro"
    jq -r '.result // ""' <<< "$saida"
    return 0
  fi
  texto=$(jq -r '[.result, .error, .api_error_status] | map(select(. != null) | tostring) | join(" ")' <<< "$saida" 2>/dev/null)
  [ -n "$texto" ] || texto="$(cat "$erro") $saida"
  rm -f "$erro"
  tipo=$(tipo_do_erro "$texto")
  echo "conta $CONTA: erro $tipo (saída $codigo): $(printf '%s' "$texto" | tr '\n' ' ' | cut -c1-300)" >&2
  return "$(codigo_do_tipo "$tipo")"
}

ordem_das_contas() {
  local preferidas
  preferidas=$(configuracao "ordem das contas" | tr ',' '\n' | tr -d ' ' || true)
  printf '%s\n' $preferidas | awk 'NF && !visto[$0]++'
}

exigir_ordem() {
  [ -n "$(ordem_das_contas)" ] && return 0
  echo "a Ordem das contas está vazia: defina com /operador-configurar (cli.sh contas mostra as contas)" >&2
  exit 3
}

rodar_auto() {
  local nome rc
  MARCA=$(mktemp)
  for nome in $(ordem_das_contas); do
    escolher_conta "$nome"
    [ "$(status)" = ok ] || continue
    touch "$MARCA"
    rodar_na_conta
    rc=$?
    case "$rc" in
      0) echo "rodou na conta $nome" >&2; return 0 ;;
      4|5|6)
        if [ -n "$(find "$RAIZ/operacao/cartoes" -type f -newer "$MARCA" 2>/dev/null | head -n 1)" ]; then
          echo "a conta $nome falhou depois de gravar no cartão: não troco de conta sozinho" >&2
          return "$rc"
        fi
        echo "conta $nome fora; tentando a próxima" >&2 ;;
      *) return "$rc" ;;
    esac
  done
  echo "nenhuma conta da Ordem das contas está disponível (cli.sh contas)" >&2
  return 3
}

primeira_conta() {
  local nome
  for nome in $(ordem_das_contas); do
    escolher_conta "$nome"
    [ "$(status)" = ok ] && { echo "$nome"; return 0; }
  done
  return 3
}

mcp() {
  command -v claude >/dev/null 2>&1 && [ -d "$PASTA_LOGIN" ] || { echo "conta $CONTA sem pasta de login: $PASTA_LOGIN" >&2; exit 3; }
  cd "$RAIZ" || exit 1
  limpo claude mcp list 2>&1 | grep -v '^Checking MCP' | grep -v '^$'
}

contas() {
  local d nome
  for d in "$CASA/.claude" "$CASA"/.claude-*; do
    [ -d "$d" ] || continue
    nome=${d##*/.claude}; nome=${nome#-}; nome=${nome:-claude}
    [[ $nome =~ ^[a-z0-9][a-z0-9-]*$ ]] || continue
    escolher_conta "$nome"
    [ "$PASTA_LOGIN" = "$(normalizar "$d")" ] || continue
    echo "$nome $(status)"
  done
}

USO="uso: cli.sh contas; cli.sh conta <nome> status | pasta | mcp | rodar <papel> ... < prompt; cli.sh auto conta | rodar <papel> ... < prompt; cli.sh regras | instrucoes <papel>"

case "${1:-}" in
  regras) regras ;;
  instrucoes) instrucoes "${2:-geral}" ;;
  contas) contas ;;
  auto)
    case "${2:-}" in
      conta) exigir_ordem; primeira_conta || { echo "nenhuma conta da Ordem das contas está logada" >&2; exit 3; } ;;
      rodar) shift 2; exigir_ordem; preparar "$@"; rodar_auto; exit $? ;;
      *) echo "$USO" >&2; exit 2 ;;
    esac ;;
  conta)
    escolher_conta "${2:-}"
    case "${3:-}" in
      status) status ;;
      pasta) echo "$PASTA_LOGIN" ;;
      mcp) mcp ;;
      rodar) shift 3; preparar "$@"; rodar_na_conta; exit $? ;;
      *) echo "$USO" >&2; exit 2 ;;
    esac ;;
  *) echo "$USO" >&2; exit 2 ;;
esac
