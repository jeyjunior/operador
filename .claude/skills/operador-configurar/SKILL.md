---
name: operador-configurar
description: Mostra e muda as configurações da operação (seção "Configurações" de operacao/docs/operacao.md) - core (clear, truth), cartões em paralelo, onde rodam os subagentes (app ou cli, com a ordem das contas), modelos e conferência. Vale na hora, para toda sessão e toda conta que abrir a operação.
disable-model-invocation: true
argument-hint: "[configuração e valor, opcional: Subagentes cli | Conferência always]"
---

# Configurar

As configurações ficam em `operacao/docs/operacao.md`, na seção `## Configurações`, uma linha `- chave: valor` cada. Elas são da operação, não da sessão nem do cartão: todo gerente lê dali antes de cada decisão (`bash .claude/hooks/config.sh resumo`), e o hook avisa as sessões abertas na mensagem seguinte do usuário. Só o usuário muda; o gerente nunca muda uma configuração sozinho. Pode rodar a qualquer hora, inclusive no meio de um cartão. Não abre cartão.

| Configuração | Valores | O que faz |
|---|---|---|
| `clear` | `sim` · `não` (padrão) | Core: linguagem simples no que o usuário lê; comando, caminho e documento ficam exatos. Vale só para o gerente. |
| `truth` | `sim` · `não` (padrão) | Core: veredito franco quando há algo para julgar, fato separado de opinião. Vale para o gerente e para os subagentes, também os que rodam no cli. |
| `Cartões em paralelo` (no painel: parallel) | `não` (padrão) · `sim` · número | `não`: um cartão aberto por vez. `sim`: sem limite; cada sessão abre o seu cartão sem perguntar, e o conflito com outro cartão aberto se resolve sozinho (veja "Conflito com outro cartão" no `/operador-iniciar`). Número: como `sim`, com esse limite. |
| `Subagentes` (Processing) | `app` (padrão) · `cli` · `cli <conta>` · `perguntar` | Onde rodam analista, conferente e papéis de fluxo. `app`: subagente normal. `cli`: automático, a primeira conta logada e, se ela cair, a próxima. `cli <conta>`: só essa conta. `perguntar`: a cada disparo. Executor e quem escreve por MCP rodam sempre no app. |
| `Ordem das contas` | nomes das contas, separados por vírgula | Ordem do `cli` automático: só essas contas, nessa ordem. Nasce vazia (cada pessoa dá os seus nomes às contas); vazia, o automático não roda. |
| `Pasta da conta <nome>` | caminho | Só quando a pasta de login da conta não é `~/.claude-<nome>`. |
| `Se a CLI falhar` | `perguntar` (padrão) · `app` | Quando nenhuma conta do cli serve (limite, login, cobrança): perguntar ao usuário ou rodar no app sem perguntar. |
| `Modelos` (Models) | `padrão` (padrão) · `setup` | `padrão`: a tabela do kit em `.claude/skills/operador-iniciar/motores.md`. `setup`: a tabela logo abaixo das linhas, com modelo e esforço por tipo de tarefa. |
| `Conferência` | `ask` (padrão) · `always` · `never` | `always`: o conferente roda em todo cartão, sem perguntar. `ask`: pergunta no fim da execução. `never`: não roda, exceto em cartão crítico (DNS, firewall, acesso, dados de pessoas), onde roda sempre. |

Com `Modelos: setup`, a tabela fica na própria seção, depois das linhas:

```markdown
- Modelos: setup

| Tipo | Modelo | Esforço |
|---|---|---|
| Pesquisa | sonnet | low |
| Análise | opus | high |
| Execução | sonnet | medium |
| Criação | sonnet | medium |
| Conferência | haiku | low |
```

**Core.** Cada módulo é um arquivo em `.claude/core/<nome>.md` e liga com a linha `- <nome>: sim`. O hook `core.sh` junta os ligados ao abrir a sessão e entrega a quem o módulo diz em `vale-para:` (`gerente` ou `todos`); quando o usuário muda, o hook `config.sh` entrega o core novo ao gerente na mensagem seguinte. `operacao/docs/core/<nome>.md` é a versão desta operação: vence a do kit, e a atualização do kit não a toca. Módulo que só existe ali também vale; mostre-o na tabela junto dos outros.

1. Leia `operacao/docs/operacao.md`. Sem ele, indique `/operador-iniciar` e pare. Rode `bash .claude/hooks/config.sh resumo`.
2. **Configuração antiga.** Se `operacao/docs/ferramentas.md` tem `## Motores`, tire a seção inteira (fica só "MCP por lugar") e deixe `## Configurações` no padrão do kit. Não traduza o valor antigo para o novo por conta própria: mostre ao usuário o que havia em "Motores" e pergunte se ele quer mudar algo do padrão. Linha `Motores:` de cartão antigo fica como histórico: não edite.
3. Mostre a tabela acima com o valor atual de cada linha (sem a linha, o padrão). Se `$ARGUMENTS` já diz o que mudar, vá ao passo 4; senão pergunte o que muda (múltipla escolha quando couber).
   - `Subagentes`: rode antes `bash .claude/bin/cli.sh contas` e ofereça só as contas `ok`; conta `sem-login` precisa do login do usuário (um PowerShell com `$env:CLAUDE_CONFIG_DIR` apontando para a pasta dela e `claude`). Escolhendo `cli` (automático), defina com o usuário a `Ordem das contas` entre as contas `ok`: mostre a lista e pergunte a ordem; nada de ordem sugerida por você. Saindo do `cli`, deixe a linha como está.
   - `Modelos: setup`: uma pergunta por tipo (pesquisa, análise, execução, conferência; opções: haiku baixo, sonnet médio, opus alto) e uma para criação; o usuário também pode escrever livre. Mostre a tabela montada antes de gravar.
4. Grave com Edit, só as linhas que mudam. Se uma linha estiver em outra seção (ex.: "Limites", de operação antiga), tire de lá e ponha em `## Configurações`; sem a seção, crie-a antes de "## Como o usuário gosta de trabalhar". Atualize a data em "Atualizado:".
5. Diga o que muda a partir de agora e siga a rotina de onde estava:
   - Subagentes, ordem, modelos e conferência: valem no próximo disparo, nesta e nas outras sessões. O que já está rodando termina onde está; antes de rodar de novo um papel que estava no ar, confira se ele terminou.
   - Paralelo desligado com mais de um cartão em "Fazendo": os abertos continuam até fechar ou pausar; só não abre outro. Paralelo ligado: para tocar outra tarefa, abra outra sessão na mesma pasta e rode `/operador-iniciar`.
   - Módulo do core: nesta sessão, passe a seguir (ou deixe de seguir) a partir de agora; as outras sessões recebem na mensagem seguinte.
