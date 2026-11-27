# Motores: onde rodam os subagentes e com quais modelos

Cada subagente roda num de dois lugares, com o modelo e o esforço do tipo de tarefa. Tudo isso vem da configuração da operação (`## Configurações` de `operacao/docs/operacao.md`), que só o usuário muda, com `/operador-configurar`. Você não pergunta o que já está configurado.

| Lugar | Como roda |
|---|---|
| **app** | subagente normal, dentro da sessão do gerente (parâmetros `model` e `effort` do disparo) |
| **cli** | `claude -p`, escondido; a resposta volta ao gerente pela saída do comando. `cli` sozinho é automático (`bash .claude/bin/cli.sh auto rodar ...`); `cli <conta>` fixa uma conta (`cli.sh conta <nome> rodar ...`) |

No cli, a conta é uma pasta de login: `~/.claude-<nome>` (e `claude` é `~/.claude`), ou a de `- Pasta da conta <nome>:` na configuração. A conta pode ser a mesma do app ou outra; o kit não distingue. No automático, o `cli.sh` usa a primeira conta logada da linha `- Ordem das contas:` (só as contas dela, na ordem em que estão; vazia, ele não roda e sai com 3) e, se ela estourar o limite, perder o login ou for cobrar uso extra, passa sozinho para a próxima, desde que o papel não tenha gravado nada no cartão. A cada chamada, o `cli.sh` entrega ao papel a regra global do usuário, o `CLAUDE.md` e as rules da operação, as travas da operação e os hooks globais do usuário. Nada é gravado na pasta de login.

## Tipos de tarefa e padrão do kit

Cada disparo é de um tipo. O analista é análise (ou pesquisa, quando só busca informação de fora); o executor é execução; o conferente é conferência; papel de fluxo usa o `Tipo:` escrito no fluxo.

| Tipo | O que é | Padrão | Sobe para opus alto quando |
|---|---|---|---|
| Pesquisa | buscar e resumir informação de fora | sonnet baixo | serve a uma decisão de segurança ou de custo |
| Análise | investigar o ambiente e propor opções | sonnet médio | há risco difícil de desfazer, ou mais de um caminho razoável |
| Execução | fazer o que o plano manda | sonnet médio | passos encadeados em que o erro de um quebra o seguinte |
| Criação | produzir conteúdo (texto, roteiro, arte) | sonnet médio | peça importante ou pública |
| Conferência | verificar contra critérios | sonnet baixo | o conferido é crítico (DNS, firewall, acesso, dados de pessoas) |

- **`Modelos: padrão`:** você sobe de nível pelos critérios acima e diz o motivo numa linha. Se um papel devolver algo raso, rode de novo um nível acima e registre.
- **`Modelos: setup`:** use exatamente a tabela da configuração (`bash .claude/hooks/config.sh modelos`). Não suba nada sozinho. Num cartão crítico com haiku, avise numa linha antes do disparo ("análise de firewall com haiku, pelo setup") e siga.

## Disparo de um papel

1. **Leia a configuração agora**, a cada disparo: `bash .claude/hooks/config.sh resumo`. Ela pode ter mudado no meio do cartão, nesta ou noutra sessão; vale o que está lá. Se um papel anterior ainda está rodando (comando em segundo plano), espere ele terminar antes de rodar o mesmo papel de novo.
2. **Lugar.** Executor e papel que escreve por MCP: app. Senão, o de `Subagentes` (`perguntar`: pergunte; sem a linha: app).
3. **MCP, só se vai rodar no cli.** Se o papel precisa de MCP (pelo tipo da tarefa, pelas `Ferramentas` do papel no fluxo e pelo `ferramentas.md`), rode `bash .claude/bin/cli.sh conta <nome> mcp` (sem tokens; no automático, a conta é a de `cli.sh auto conta`) e procure o MCP pelo nome. Conectado: siga. Ausente ou desconectado, pergunte em múltipla escolha:
   1. **Habilitar nessa conta:** explique como (no claude.ai com essa conta, ou num PowerShell com `$env:CLAUDE_CONFIG_DIR` apontando para a pasta dela, `claude` e `/mcp`); o login é dele. Espere o aviso, rode `mcp` de novo e só siga com o MCP conectado.
   2. **Rodar no app:** o papel vira subagente normal aqui.
   3. **Abortar o passo:** o cartão fica no `Status` em que está, com o motivo em "Execução"; a próxima sessão retoma dali. Não cancele o cartão.

   Grave em "MCP por lugar" de `ferramentas.md` o que aquela conta tem, para não perguntar de novo.
4. **Modelo e esforço**, pelo tipo da tarefa (padrão ou setup).
5. **Avise numa linha e dispare**, por exemplo "análise → cli conta1, sonnet médio (sem risco)". Registre em "Execução" do `cartao.md` o lugar (e a conta, no cli: no automático, a da linha "rodou na conta" que o `cli.sh` imprime), o modelo e o esforço de cada papel.

**No cli**, com o prompt pela entrada padrão (`auto rodar` no automático, `conta <nome> rodar` na conta fixa):

```bash
bash .claude/bin/cli.sh auto rodar analista --model sonnet --effort medium "Bash(ssh casa *)" "mcp__claude_ai_Trello__trelloRead*" <<'PROMPT'
<o mesmo prompt que iria para o subagente>
PROMPT
```

- O papel é `analista`, `conferente` ou `geral` (papel de fluxo: o texto do papel vai no prompt). Esforço: `low`, `medium` ou `high`.
- Leitura, pesquisa e gravação já estão liberadas; as travas da operação valem e o papel só grava em `entregas/` e `backups/`. Passe só o que o papel precisa a mais: o acesso ao servidor e as ferramentas **de leitura** do MCP, com o nome que aquela conta usa (a coluna "Leitura liberada" de "MCP por lugar" em `ferramentas.md`; se faltar, monte a lista e mostre ao usuário antes). Nunca libere ferramenta de MCP que escreve. O "só leitura" no servidor continua por instrução do papel.
- A saída do comando é a resposta do papel. Papel longo: rode o comando em segundo plano e leia quando terminar.
- Códigos de saída: 0 ok, 3 nenhuma conta disponível, 4 limite, 5 sem login, 6 cobrança de uso extra, 1 outro erro. Com 3 a 6, siga `- Se a CLI falhar:` (`app`: rode no app e diga numa linha; `perguntar` ou sem a linha: mostre o erro e pergunte). Com 1, mostre o erro e pergunte.
